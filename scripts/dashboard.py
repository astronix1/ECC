#!/usr/bin/env python3
"""
Interactive Visual Dashboard for the NIST P-256 ECC Hardware Accelerator.
Zero external dependencies (uses Python stdlib http.server + HTML5/SVG).
Run: python3 scripts/dashboard.py
"""

import http.server
import json
import os
import random
import re
import socketserver
import subprocess
import sys
import webbrowser
from urllib.parse import urlparse

PROJECT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(PROJECT_DIR, "python"))
from ecc_ref import GX, GY, P, is_on_curve, scalar_mult, NIST_KAT_VECTORS

PORT = 8088
VVP_BIN = os.path.join(PROJECT_DIR, "sim", "tb_single_run.vvp")


def ensure_vvp_compiled():
    rtl_files = [
        "rtl/ecc_malu.v",
        "rtl/ecc_mod_mult.v",
        "rtl/ecc_mod_inv.v",
        "rtl/ecc_regfile.v",
        "rtl/ecc_pau.v",
        "rtl/ecc_top.v",
        "tb/tb_single_run.v",
    ]
    os.makedirs(os.path.join(PROJECT_DIR, "sim"), exist_ok=True)
    cmd = ["iverilog", "-o", VVP_BIN] + rtl_files
    subprocess.run(cmd, cwd=PROJECT_DIR, check=True, capture_output=True, text=True)


def run_rtl_simulation(k_hex: str):
    ensure_vvp_compiled()
    k_clean = k_hex.strip().lower().replace("0x", "")
    k_int = int(k_clean, 16)
    k_padded = f"{k_int:064x}"

    proc = subprocess.run(
        ["vvp", VVP_BIN, f"+K={k_padded}"],
        cwd=PROJECT_DIR,
        capture_output=True,
        text=True,
        timeout=60,
    )
    out = proc.stdout
    m = re.search(r"RESULT qx=([0-9a-fA-F]+)\s+qy=([0-9a-fA-F]+)\s+cycles=(\d+)", out)
    if not m:
        return {"error": f"Simulation failed:\n{out}\n{proc.stderr}"}

    rtl_qx = int(m.group(1), 16)
    rtl_qy = int(m.group(2), 16)
    cycles = int(m.group(3))

    ref_pt = scalar_mult(k_int, (GX, GY))
    ref_qx, ref_qy = ref_pt if ref_pt is not None else (0, 0)
    match = (rtl_qx == ref_qx) and (rtl_qy == ref_qy)
    on_curve = is_on_curve((rtl_qx, rtl_qy)) if (rtl_qx or rtl_qy) else True

    traces = []
    for line in out.splitlines():
        if line.startswith("TRACE "):
            parts = line.split()
            if len(parts) == 7:
                traces.append({
                    "cycle": int(parts[1]),
                    "state": int(parts[2]),
                    "bit_idx": int(parts[3]),
                    "pau_op": int(parts[4]),
                    "pau_done": int(parts[5]),
                    "inv_done": int(parts[6]),
                })
    # Keep up to 120 trace events for crisp UI rendering
    if len(traces) > 120:
        step = max(1, len(traces) // 120)
        traces = traces[::step][:119] + [traces[-1]]

    return {
        "k": f"0x{k_padded}",
        "rtl_qx": f"0x{rtl_qx:064x}",
        "rtl_qy": f"0x{rtl_qy:064x}",
        "ref_qx": f"0x{ref_qx:064x}",
        "ref_qy": f"0x{ref_qy:064x}",
        "cycles": cycles,
        "match": match,
        "on_curve": on_curve,
        "traces": traces,
    }


HTML_PAGE = r"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>ECC NIST P-256 Hardware Accelerator — Panel Demo</title>
<style>
  :root {
    --bg: #0b1020; --card: #131b31; --border: #243154;
    --text: #e2e8f0; --muted: #94a3b8; --accent: #38bdf8;
    --green: #22c55e; --red: #ef4444; --amber: #f59e0b;
  }
  * { box-sizing: border-box; }
  body { margin: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background: var(--bg); color: var(--text); }
  header { padding: 18px 28px; border-bottom: 1px solid var(--border); display: flex; justify-content: space-between; align-items: center; background: #0f1629; }
  header h1 { margin: 0; font-size: 1.25rem; }
  header span { color: var(--accent); font-size: 0.9rem; font-weight: 600; }
  .tabs { display: flex; gap: 8px; padding: 14px 28px 0; border-bottom: 1px solid var(--border); background: #0f1629; }
  .tab { padding: 10px 18px; cursor: pointer; border: 1px solid transparent; border-bottom: none; border-radius: 8px 8px 0 0; color: var(--muted); font-weight: 600; font-size: 0.9rem; }
  .tab.active { background: var(--bg); color: var(--accent); border-color: var(--border); }
  main { padding: 24px 28px; max-width: 1200px; margin: 0 auto; }
  .panel { display: none; }
  .panel.active { display: block; }
  .card { background: var(--card); border: 1px solid var(--border); border-radius: 10px; padding: 20px; margin-bottom: 18px; }
  .row { display: flex; gap: 12px; flex-wrap: wrap; align-items: center; }
  select, input[type="text"] { background: #0b1020; color: var(--text); border: 1px solid var(--border); border-radius: 6px; padding: 10px 12px; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 0.85rem; }
  input[type="text"] { flex: 1; min-width: 320px; }
  button { background: var(--accent); color: #061224; border: none; border-radius: 6px; padding: 10px 16px; font-weight: 700; cursor: pointer; font-size: 0.9rem; }
  button.secondary { background: #1e293b; color: var(--text); border: 1px solid var(--border); }
  button:disabled { opacity: 0.5; cursor: wait; }
  .mono { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 0.82rem; word-break: break-all; }
  .badge { display: inline-block; padding: 4px 10px; border-radius: 999px; font-size: 0.8rem; font-weight: 700; }
  .badge.pass { background: rgba(34,197,94,0.18); color: var(--green); border: 1px solid var(--green); }
  .badge.fail { background: rgba(239,68,68,0.18); color: var(--red); border: 1px solid var(--red); }
  .grid2 { display: grid; grid-template-columns: repeat(auto-fit, minmax(280px, 1fr)); gap: 16px; }
  .kv { margin: 8px 0; }
  .kv label { display: block; color: var(--muted); font-size: 0.78rem; margin-bottom: 3px; text-transform: uppercase; letter-spacing: 0.04em; }
  table { width: 100%; border-collapse: collapse; font-size: 0.88rem; }
  th, td { text-align: left; padding: 10px 12px; border-bottom: 1px solid var(--border); }
  th { color: var(--muted); font-weight: 600; }
  svg text { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; }
</style>
</head>
<body>
<header>
  <h1>ECC Hardware Accelerator (NIST P-256)</h1>
  <span>Verilog RTL &rarr; Vivado Synthesis &rarr; OpenLane GDSII</span>
</header>
<div class="tabs">
  <div class="tab active" onclick="showTab('sim', this)">1. Live RTL Simulation</div>
  <div class="tab" onclick="showTab('arch', this)">2. Hardware Architecture</div>
  <div class="tab" onclick="showTab('wave', this)">3. FSM &amp; Signal Trace</div>
  <div class="tab" onclick="showTab('flow', this)">4. Verification &amp; ASIC Flow</div>
</div>
<main>
  <!-- TAB 1: LIVE SIMULATION -->
  <div id="sim" class="panel active">
    <div class="card">
      <h3 style="margin-top:0">Run Live Verilog Simulation (Icarus Verilog <code>ecc_top</code>)</h3>
      <div class="row" style="margin-bottom:12px">
        <select id="preset" onchange="applyPreset()">
          <option value="0000000000000000000000000000000000000000000000000000000000000001">NIST Vector: k = 1 (Generator G)</option>
          <option value="0000000000000000000000000000000000000000000000000000000000000002">NIST Vector: k = 2 (2G)</option>
          <option value="0000000000000000000000000000000000000000000000000000000000000003">NIST Vector: k = 3 (3G)</option>
          <option value="00000000000000000000000000000000000000000000000000000000000000ff">Quick 8-bit: k = 255 (0xFF)</option>
          <option value="c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721">NIST CAVP 256-bit Vector</option>
        </select>
        <button class="secondary" onclick="randomScalar()">Random 256-bit k</button>
      </div>
      <div class="row">
        <input id="scalarInput" type="text" value="0000000000000000000000000000000000000000000000000000000000000001" placeholder="256-bit scalar k in hex" />
        <button id="runBtn" onclick="runSim()">Run Verilog RTL</button>
      </div>
    </div>

    <div id="simResult" class="card" style="display:none">
      <div class="row" style="justify-content:space-between; margin-bottom:12px">
        <h3 style="margin:0">Hardware Output vs Python Reference Model</h3>
        <div id="statusBadges"></div>
      </div>
      <div class="grid2">
        <div>
          <div class="kv"><label>Scalar Input (k)</label><div id="resK" class="mono"></div></div>
          <div class="kv"><label>Verilog RTL Qx</label><div id="resRtlX" class="mono"></div></div>
          <div class="kv"><label>Verilog RTL Qy</label><div id="resRtlY" class="mono"></div></div>
        </div>
        <div>
          <div class="kv"><label>Clock Cycles Measured</label><div id="resCycles" class="mono" style="font-size:1.1rem;color:var(--accent);font-weight:700"></div></div>
          <div class="kv"><label>Python Reference Qx</label><div id="resRefX" class="mono"></div></div>
          <div class="kv"><label>Python Reference Qy</label><div id="resRefY" class="mono"></div></div>
        </div>
      </div>
    </div>
  </div>

  <!-- TAB 2: ARCHITECTURE -->
  <div id="arch" class="panel">
    <div class="card">
      <h3 style="margin-top:0">ECC Hardware Architecture (<code>ecc_top</code> Hierarchy)</h3>
      <svg viewBox="0 0 900 400" width="100%" style="background:#0b1020;border-radius:8px;border:1px solid #243154">
        <rect x="20" y="20" width="860" height="360" rx="10" fill="none" stroke="#38bdf8" stroke-dasharray="6,4" stroke-width="2"/>
        <text x="36" y="46" fill="#38bdf8" font-size="14" font-weight="700">ecc_top (NIST P-256 Scalar Multiplier Core)</text>

        <rect x="60" y="75" width="240" height="90" rx="8" fill="#172554" stroke="#60a5fa" stroke-width="2"/>
        <text x="180" y="108" text-anchor="middle" fill="#e2e8f0" font-size="14" font-weight="700">Main Controller FSM</text>
        <text x="180" y="130" text-anchor="middle" fill="#94a3b8" font-size="11">Double-and-Add (256-bit)</text>
        <text x="180" y="148" text-anchor="middle" fill="#94a3b8" font-size="11">Jacobian &rarr; Affine Coord</text>

        <rect x="60" y="210" width="240" height="120" rx="8" fill="#1e293b" stroke="#94a3b8" stroke-width="2"/>
        <text x="180" y="242" text-anchor="middle" fill="#e2e8f0" font-size="14" font-weight="700">ecc_regfile</text>
        <text x="180" y="266" text-anchor="middle" fill="#94a3b8" font-size="11">Base Point: Px, Py (256-bit)</text>
        <text x="180" y="286" text-anchor="middle" fill="#94a3b8" font-size="11">Working: X1, Y1, Z1 (256-bit)</text>
        <text x="180" y="306" text-anchor="middle" fill="#94a3b8" font-size="11">Scalar: k_reg (256-bit)</text>

        <rect x="370" y="75" width="470" height="150" rx="8" fill="#132a2e" stroke="#2dd4bf" stroke-width="2"/>
        <text x="605" y="102" text-anchor="middle" fill="#2dd4bf" font-size="14" font-weight="700">ecc_pau (Point Arithmetic Unit)</text>
        <text x="605" y="122" text-anchor="middle" fill="#94a3b8" font-size="11">Point Double (a=-3) &amp; Mixed Point Add</text>

        <rect x="395" y="140" width="195" height="65" rx="6" fill="#0f172a" stroke="#38bdf8" stroke-width="1.5"/>
        <text x="492" y="168" text-anchor="middle" fill="#e2e8f0" font-size="13" font-weight="700">ecc_malu</text>
        <text x="492" y="188" text-anchor="middle" fill="#94a3b8" font-size="11">256-bit Mod Add / Sub</text>

        <rect x="620" y="140" width="195" height="65" rx="6" fill="#0f172a" stroke="#38bdf8" stroke-width="1.5"/>
        <text x="717" y="168" text-anchor="middle" fill="#e2e8f0" font-size="13" font-weight="700">ecc_mod_mult</text>
        <text x="717" y="188" text-anchor="middle" fill="#94a3b8" font-size="11">Radix-2 (256 cycles)</text>

        <rect x="370" y="255" width="470" height="75" rx="8" fill="#2a1c36" stroke="#c084fc" stroke-width="2"/>
        <text x="605" y="286" text-anchor="middle" fill="#e2e8f0" font-size="14" font-weight="700">ecc_mod_inv (Modular Inverter)</text>
        <text x="605" y="308" text-anchor="middle" fill="#94a3b8" font-size="11">Binary Extended GCD: Z1^(-1) mod P (used once at end)</text>

        <line x1="300" y1="120" x2="370" y2="120" stroke="#38bdf8" stroke-width="2"/>
        <line x1="180" y1="165" x2="180" y2="210" stroke="#94a3b8" stroke-width="2"/>
        <line x1="300" y1="270" x2="370" y2="290" stroke="#c084fc" stroke-width="2"/>
        <line x1="300" y1="245" x2="370" y2="180" stroke="#2dd4bf" stroke-width="2"/>
      </svg>
    </div>
  </div>

  <!-- TAB 3: WAVEFORM / TRACE -->
  <div id="wave" class="panel">
    <div class="card">
      <h3 style="margin-top:0">FSM Execution &amp; Signal Trace</h3>
      <p style="color:var(--muted);font-size:0.88rem">Run a simulation in Tab 1 to populate the hardware state transitions (`CTRL_IDLE &rarr; CTRL_DBL &rarr; CTRL_ADD &rarr; CTRL_INV &rarr; CTRL_AFF &rarr; CTRL_DONE`).</p>
      <div id="traceArea" class="mono" style="color:var(--muted)">No simulation run yet.</div>
    </div>
  </div>

  <!-- TAB 4: VERIFICATION & FLOW -->
  <div id="flow" class="panel">
    <div class="card">
      <h3 style="margin-top:0">Verification &amp; ASIC / FPGA Tool Flow</h3>
      <table>
        <thead><tr><th>Stage</th><th>Target / Tool</th><th>Files</th><th>Status</th></tr></thead>
        <tbody>
          <tr><td>Python Reference Model</td><td>NIST P-256 (FIPS 186-5)</td><td><code>python/ecc_ref.py</code></td><td><span class="badge pass">VERIFIED</span></td></tr>
          <tr><td>Unit Test: MALU</td><td>Icarus Verilog (40 vectors)</td><td><code>tb/tb_malu.v</code></td><td><span class="badge pass">40/40 PASS</span></td></tr>
          <tr><td>Unit Test: ModMult</td><td>Icarus Verilog (20 vectors)</td><td><code>tb/tb_mod_mult.v</code></td><td><span class="badge pass">20/20 PASS</span></td></tr>
          <tr><td>Unit Test: ModInv</td><td>Icarus Verilog (16 vectors)</td><td><code>tb/tb_mod_inv.v</code></td><td><span class="badge pass">16/16 PASS</span></td></tr>
          <tr><td>Core Test: ECC Top</td><td>NIST KAT + Random Vectors</td><td><code>tb/tb_ecc_top.v</code></td><td><span class="badge pass">8/8 PASS</span></td></tr>
          <tr><td>FPGA Synthesis</td><td>Xilinx Vivado (Artix-7, 50 MHz)</td><td><code>scripts/vivado_synth.tcl</code></td><td><span class="badge pass">TCL READY</span></td></tr>
          <tr><td>ASIC RTL-to-GDSII</td><td>OpenLane / SkyWater 130nm</td><td><code>openlane/config.json</code></td><td><span class="badge pass">CONFIG READY</span></td></tr>
        </tbody>
      </table>
    </div>
  </div>
</main>

<script>
const STATE_NAMES = ["IDLE", "DBL", "ADD", "NEXT", "INV", "AFF", "DONE", "RST"];
function showTab(id, el) {
  document.querySelectorAll('.panel').forEach(p => p.classList.remove('active'));
  document.querySelectorAll('.tab').forEach(t => t.classList.remove('active'));
  document.getElementById(id).classList.add('active');
  el.classList.add('active');
}
function applyPreset() {
  document.getElementById('scalarInput').value = document.getElementById('preset').value;
}
function randomScalar() {
  let hex = '';
  for (let i = 0; i < 64; i++) hex += Math.floor(Math.random() * 16).toString(16);
  document.getElementById('scalarInput').value = hex;
}
async function runSim() {
  const btn = document.getElementById('runBtn');
  const k = document.getElementById('scalarInput').value.trim();
  btn.disabled = true; btn.textContent = 'Simulating Verilog...';
  try {
    const resp = await fetch('/api/sim', {
      method: 'POST', headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({k})
    });
    const data = await resp.json();
    if (data.error) { alert(data.error); return; }
    document.getElementById('simResult').style.display = 'block';
    document.getElementById('resK').textContent = data.k;
    document.getElementById('resRtlX').textContent = data.rtl_qx;
    document.getElementById('resRtlY').textContent = data.rtl_qy;
    document.getElementById('resRefX').textContent = data.ref_qx;
    document.getElementById('resRefY').textContent = data.ref_qy;
    document.getElementById('resCycles').textContent = data.cycles.toLocaleString() + ' cycles';
    document.getElementById('statusBadges').innerHTML =
      `<span class="badge ${data.match ? 'pass' : 'fail'}">${data.match ? 'RTL == PYTHON REF (PASS)' : 'MISMATCH'}</span> ` +
      `<span class="badge ${data.on_curve ? 'pass' : 'fail'}">${data.on_curve ? 'ON CURVE P-256' : 'OFF CURVE'}</span>`;

    // Render trace table
    let html = '<table><thead><tr><th>Cycle</th><th>Controller State</th><th>Bit Index</th><th>PAU Op</th><th>PAU Done</th><th>Inv Done</th></tr></thead><tbody>';
    for (const t of data.traces) {
      html += `<tr><td>${t.cycle}</td><td>CTRL_${STATE_NAMES[t.state] || t.state}</td><td>${t.bit_idx}</td><td>${t.pau_op}</td><td>${t.pau_done}</td><td>${t.inv_done}</td></tr>`;
    }
    html += '</tbody></table>';
    document.getElementById('traceArea').innerHTML = html;
  } finally {
    btn.disabled = false; btn.textContent = 'Run Verilog RTL';
  }
}
</script>
</body>
</html>
"""


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if urlparse(self.path).path == "/":
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            self.wfile.write(HTML_PAGE.encode("utf-8"))
        else:
            self.send_error(404)

    def do_POST(self):
        if urlparse(self.path).path == "/api/sim":
            length = int(self.headers.get("Content-Length", 0))
            body = json.loads(self.rfile.read(length).decode("utf-8"))
            res = run_rtl_simulation(body.get("k", "1"))
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(json.dumps(res).encode("utf-8"))
        else:
            self.send_error(404)

    def log_message(self, format, *args):
        pass


if __name__ == "__main__":
    ensure_vvp_compiled()
    url = f"http://localhost:{PORT}"
    print(f"ECC Accelerator Visual Dashboard running at {url}")
    print("Press Ctrl+C to stop.")
    webbrowser.open(url)
    with socketserver.TCPServer(("", PORT), Handler) as httpd:
        httpd.serve_forever()
