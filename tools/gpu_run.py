"""Run a windowed Godot test safely: one GPU job at a time on this laptop, and never left running.

usage: python tools/gpu_run.py [--timeout SECONDS] [--exe PATH] -- <godot arguments>
  python tools/gpu_run.py --timeout 60 -- res://tests/look_island.tscn

Waits for F:/Game Dev/gpu.lock (shared with the other project and with ComfyUI), holds it only while Godot runs,
adds --path, --resolution 1920x1080 and --max-fps 60, and kills Godot and its children at the timeout.
"""
import os, pathlib, re, subprocess, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
_git = ROOT / ".git"
# in a worktree .git is a file that points into the main checkout: everybody has to share the one lock beside that
MAIN = pathlib.Path(_git.read_text().split(":", 1)[1].strip()).parents[2] if _git.is_file() else ROOT
LOCK = MAIN.parent / "gpu.lock"
GODOT = os.environ.get("GODOT", "E:/GameEngines/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe")
WAIT = 1200


def alive(pid):
    out = subprocess.run(["tasklist", "/FI", f"PID eq {pid}", "/NH"], capture_output=True, text=True).stdout
    return re.search(rf"\b{pid}\b", out) is not None


def drop(text):
    """Remove the lock, but only while it is still the one that says `text`: somebody else may have a fresh one by now."""
    aside = LOCK.with_name(f"gpu.lock.{os.getpid()}.old")
    try:
        if LOCK.read_text(encoding="utf-8", errors="replace").strip() != text:
            return
        os.replace(LOCK, aside)
        if aside.read_text(encoding="utf-8", errors="replace").strip() == text:
            aside.unlink()
        else:
            os.replace(aside, LOCK)
    except OSError:
        pass


def take(what):
    end, said = time.time() + WAIT, None
    while time.time() < end:
        try:
            mine = f"WinCap_Dig_2, {what}, PID {os.getpid()}, {time.strftime('%Y-%m-%d %H:%M:%S')}"
            with open(LOCK, "x", encoding="utf-8") as f:
                f.write(mine + "\n")
            return mine
        except FileExistsError:
            pass
        try:
            text = LOCK.read_text(encoding="utf-8", errors="replace").strip()
        except FileNotFoundError:
            continue
        pid = re.search(r"pid\D{0,3}(\d+)", text, re.I)
        if pid and not alive(pid[1]):
            drop(text)
            continue
        if text != said:
            print(f"[gpu] waiting: {text}", flush=True)
            said = text
        time.sleep(3)
    sys.exit("[gpu] gave up waiting for the GPU")


def main():
    args = sys.argv[1:]
    own, game = (args[: args.index("--")], args[args.index("--") + 1:]) if "--" in args else ([], args)
    timeout = float(own[own.index("--timeout") + 1]) if "--timeout" in own else 120
    exe = own[own.index("--exe") + 1] if "--exe" in own else GODOT
    cmd = [exe] + ([] if "--exe" in own else ["--path", str(ROOT)]) + ["--resolution", "1920x1080", "--max-fps", "60", *game]
    mine = take(" ".join(game)[:80] or "game")
    proc = None
    try:
        proc = subprocess.Popen(cmd, cwd=ROOT)
        try:
            code = proc.wait(timeout)
        except subprocess.TimeoutExpired:
            print(f"[gpu] stopped after {timeout:.0f} s", flush=True)
            code = 124
    finally:
        if proc and proc.poll() is None:
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True)
        drop(mine)
    sys.exit(code)


if __name__ == "__main__":
    main()
