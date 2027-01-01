"""All tests of the game, each in its own headless Godot with its own time limit.

usage: python tests/run_all.py [--quick] [--jobs 3] [--balance NORMAL,EASY,NEW] [name ...]

A suite passes when Godot ends with code 0, no line starts with FAIL and the output has no SCRIPT ERROR (Godot can end with 0 after one).
A suite that runs past its limit is killed with all its children and called HANG. Output goes to .local/out/tests/<name>.txt.
user:// is moved into .local/out/tests/appdata for the run, so the player's saves are never touched.
Godot comes from the GODOT environment variable, else from tools/gpu_run.py.
"""
import argparse, concurrent.futures as futures, json, os, pathlib, re, subprocess, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / ".local" / "out" / "tests"
sys.path.insert(0, str(ROOT / "tools"))
from gpu_run import GODOT

# name, script in tests/, arguments, limit in seconds, part of --quick
SUITES = [
    ("core_a", "wild_core", ["barriers", "island", "young", "fight", "powers"], 600, True),
    ("core_b", "wild_core", ["larder", "answers", "speed", "sea", "fish", "home", "rain"], 600, True),
    *[(f"barrier{i}", "barrier_probe", [str(i)], 700, i in (0, 6, 9)) for i in range(10)],
    ("ways", "ways_test", [], 700, False),
    ("cliff", "cliff_probe", [], 1200, False),
    ("hazards", "hazards_test", [], 700, True),
    ("moments", "moments_test", [], 400, True),
    ("words", "words_test", [], 300, True),
    ("fuzz", "fuzz_test", [], 700, False),
    ("parts", "parts_test", [], 400, True),
    ("guide", "guide_test", [], 700, True),
    ("lesson", "lesson_test", [], 400, True),
    ("first_journey", "first_journey", [], 700, False),
    ("soak_game", "soak_game", [], 600, False),
    ("shaper", "shaper_test", [], 200, True),
    ("wild_flow", "wild_flow", [], 400, True),
    ("help_switch", "help_switch", [], 200, True),
    ("wild_input", "wild_input_test", [], 200, True),
    ("ink", "ink_test", [], 120, True),
    ("lap", "lap_test", [], 200, True),
    ("pulse", "pulse_test", [], 120, True),
    ("voice", "voice_test", [], 200, True),
    ("sea", "sea_test", [], 200, True),
    ("fuzz_hands", "fuzz_hands", [], 300, True),
    ("moves", "moves_test", [], 500, False),
    ("motion", "motion", [], 120, True),
    ("shaders", "shaders", [], 120, True),
    ("fights", "fights_test", [], 900, False),
    ("long", "long_test", [], 900, False),
]
ALONE = ["balance"]                  # it runs three Godots of its own, after everybody else


def kill(proc):
    if proc.poll() is None:
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True)
        try:
            proc.wait(10)
        except subprocess.TimeoutExpired:
            pass


def env():
    e = dict(os.environ)
    e["APPDATA"] = str(OUT / "appdata")
    return e


def run(script, args, limit, log):
    """(code or None for a hang, output)"""
    cmd = [GODOT, "--headless", "--path", str(ROOT), "--script", f"res://tests/{script}.gd", "--", *args]
    with open(log, "w", encoding="utf-8", errors="replace") as f:
        proc = subprocess.Popen(cmd, cwd=ROOT, stdout=f, stderr=subprocess.STDOUT, env=env())
        try:
            code = proc.wait(limit)
        except subprocess.TimeoutExpired:
            code = None
        finally:
            kill(proc)
    return code, log.read_text(encoding="utf-8", errors="replace")


def first_bad(text):
    for line in text.splitlines():
        if line.startswith("FAIL") or "SCRIPT ERROR" in line:
            return line.strip()[:150]
    return ""


def suite(name, script, args, limit):
    start = time.time()
    code, text = run(script, args, limit, OUT / f"{name}.txt")
    bad = first_bad(text)
    if code is None:
        state = "HANG"
    elif code != 0 or bad:
        state = "FAIL"
        bad = bad or f"ended with code {code}"
    else:
        state = "PASS"
    return name, state, time.time() - start, bad


def balance(counts, judge, jobs=3):
    """Journeys of the late, clumsy player (tests/person.gd). counts: normal, easy, new player."""
    start = time.time()
    normal, easy, new = counts
    shards = []
    for mode, n in (("normal", normal), ("easy", easy), ("new", new)):
        step = max(1, -(-n // (2 if mode == "normal" else 1)))
        for k in range(0, n, step):
            shards.append((mode, k, min(step, n - k)))
    OUT.joinpath("balance").mkdir(exist_ok=True)

    def one(shard):
        mode, at, n = shard
        out = OUT / "balance" / f"{mode}{at}.jsonl"
        out.unlink(missing_ok=True)
        code, text = run("runs", [f"mode={mode}", f"from={at}", f"runs={n}", f"out={out}"], 3600, OUT / "balance" / f"{mode}{at}.txt")
        rows = [json.loads(x) for x in out.read_text().splitlines()] if out.exists() else []
        bad = first_bad(text) or ("" if code == 0 else "HANG" if code is None else f"ended with code {code}")
        return rows, bad

    with futures.ThreadPoolExecutor(min(max(jobs, 1), 3)) as pool:
        results = list(pool.map(one, shards))
    rows = [r for got, _ in results for r in got]
    bad = [b for _, b in results if b]
    report = []
    for mode, n in (("normal", normal), ("easy", easy), ("new", new)):
        mine = [r for r in rows if r["mode"] == mode]
        if not n:
            continue
        length = 3 if mode == "new" else 5
        won = len({r["run"] for r in mine if r["i"] == length - 1 and r["over"] == "won"})
        losses, mins, lines = [], [], []
        for i in range(length):
            here = [r for r in mine if r["i"] == i]
            losses.append(sum(sum(r["deaths"].values()) for r in here) / len(here) if here else 0.0)
            mins.append(sorted(r["time"] for r in here)[len(here) // 2] / 60.0 if here else 0.0)
        causes = {}
        for r in mine:
            for k, v in r["deaths"].items():
                causes[k] = causes.get(k, 0) + v
        report.append(f"{mode}: won {won} of {n}; losses per island " + " ".join(f"{x:.1f}" for x in losses)
                      + "; minutes " + " ".join(f"{x:.1f}" for x in mins)
                      + "; all dead " + str(sum(r["again"] for r in mine)) + "; losses by cause " + str(dict(sorted(causes.items(), key=lambda c: -c[1]))))
        if judge:
            need = {"normal": -(-6 * n // 8), "new": n, "easy": -(-7 * n // 8)}[mode]
            if won < need:
                bad.append(f"FAIL {mode}: won {won} of {n}, at least {need}")
            if mode == "normal" and not (losses[3] < losses[2] and losses[3] < losses[4]):
                bad.append("FAIL normal: island 4 is no rest (losses %.1f %.1f %.1f)" % tuple(losses[2:5]))
            if any(x > 10.0 for x in losses):
                bad.append(f"FAIL {mode}: an island above 10 losses on average")
    (OUT / "balance.txt").write_text("\n".join(report + bad) + "\n", encoding="utf-8")
    print("\n".join(report))
    return "balance", "FAIL" if bad else "PASS", time.time() - start, bad[0] if bad else ""


def main():
    p = argparse.ArgumentParser()
    p.add_argument("names", nargs="*")
    p.add_argument("--quick", action="store_true")
    p.add_argument("--jobs", type=int, default=3)
    p.add_argument("--balance", default="8,0,4", help="journeys: normal,easy,new player")
    a = p.parse_args()
    (OUT / "appdata").mkdir(parents=True, exist_ok=True)
    names = [s[0] for s in SUITES] + ALONE
    unknown = [n for n in a.names if n not in names]
    if unknown:
        sys.exit(f"no such suite: {', '.join(unknown)}; there are {', '.join(names)}")
    todo = [s for s in SUITES if (s[0] in a.names if a.names else s[4] or not a.quick)]
    alone = [n for n in ALONE if (n in a.names if a.names else not a.quick)]
    real = pathlib.Path(os.environ.get("APPDATA", ".")) / "Godot" / "app_userdata" / "Null Gene"
    saves = {f: f.stat().st_mtime for f in real.glob("wild*.json")}
    start, results = time.time(), []
    with futures.ThreadPoolExecutor(min(max(a.jobs, 1), 4)) as pool:
        jobs = [pool.submit(suite, *s[:4]) for s in todo]
        for j in futures.as_completed(jobs):
            r = j.result()
            results.append(r)
            print(f"{r[1]:4}  {r[0]:14} {r[2]:6.0f} s  {r[3]}", flush=True)
    if "balance" in alone:
        counts = [int(x) for x in a.balance.split(",")]
        results.append(balance(counts, a.balance == "8,0,4", a.jobs))
    print("\n--- all")
    order = {n: i for i, n in enumerate(names)}
    for r in sorted(results, key=lambda r: order[r[0]]):
        print(f"{r[1]:4}  {r[0]:14} {r[2]:6.0f} s  {r[3]}")
    changed = [f.name for f, t in saves.items() if f.exists() and f.stat().st_mtime != t]
    if changed:
        print(f"FAIL  the player's saves changed: {', '.join(changed)}")
    good = sum(r[1] == "PASS" for r in results)
    print(f"{good} of {len(results)} passed in {time.time() - start:.0f} s")
    sys.exit(0 if good == len(results) and not changed else 1)


if __name__ == "__main__":
    main()
