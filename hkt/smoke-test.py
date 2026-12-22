#!/usr/bin/env python3
"""Test a running playground: ./smoke-test.py [URL] [--no-sandbox]

--no-sandbox skips the checks that need real containers.
Close other browser sessions first: the last check expects no containers to remain.
"""
import json, pathlib, sys, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

args = [a for a in sys.argv[1:] if not a.startswith("--")]
URL = (args[0] if args else "http://127.0.0.1:5001").rstrip("/")
SANDBOX = "--no-sandbox" not in sys.argv
EXAMPLES = pathlib.Path(__file__).resolve().parent / "examples"
FUNCTOR = (EXAMPLES / "functor.rs").read_text()
CRASH = (EXAMPLES / "compiler-crash.rs").read_text()
CRASHED = "HKT compiler crashed"


def get(path):
    with urllib.request.urlopen(URL + path, timeout=60) as r:
        return json.load(r)


def post(path, code, crate="bin", **kw):
    body = dict(channel="stable", mode="debug", edition="2021", crateType=crate, tests=False, backtrace=False, code=code)
    body.update(kw)
    req = urllib.request.Request(URL + path, json.dumps(body).encode(), {"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=90) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        return {"success": False, "http": e.code, "error": e.read().decode(), "stdout": "", "stderr": "", "code": ""}


def need(ok, result):
    assert ok, json.dumps(result)[:1500]


def versions():
    # A server that has just started answers with an error until it has asked the compiler.
    for attempt in range(30):
        try:
            r = get("/meta/versions")
            break
        except urllib.error.HTTPError:
            if attempt == 29:
                raise
            time.sleep(1)
    need(r["stable"]["rustc"]["version"].startswith("1.68"), r)

def plain_program():
    r = post("/execute", 'fn main() { println!("hi {}", 6 * 7); }')
    need(r["success"] and r["stdout"] == "hi 42\n", r)

def hkt_debug():
    r = post("/execute", FUNCTOR)
    need(r["success"] and r["stdout"] == "Some(21)\n[0.5, 1.0, 1.5]\n", r)

def hkt_release():
    r = post("/execute", FUNCTOR, mode="release")
    need(r["success"] and "Some(21)" in r["stdout"], r)

def feature_gates():
    r = post("/execute", "#![feature(never_type)] fn f() -> Option<!> { None } fn main() { f(); }")
    need(r["success"], r)

def output(target, expected, mode="debug"):
    def test():
        r = post("/compile", FUNCTOR, target=target, mode=mode, assemblyFlavor="att",
                 demangleAssembly="demangle", processAssembly="filter")
        need(r["success"] and expected in r["code"], r)
    test.__name__ = f"output_{target}_{mode}"
    return test

def unit_tests():
    code = "/// ```\n/// not a doc test\n/// ```\npub fn f() -> u8 { 1 }\n#[test] fn passes() { assert_eq!(f(), 1); }"
    r = post("/execute", code, crate="lib", tests=True)
    need(r["success"] and "1 passed" in r["stdout"], r)

def type_error():
    r = post("/execute", 'fn main() { let x: u8 = "a"; }')
    need(not r["success"] and "E0308" in r["stderr"] and CRASHED not in r["stderr"], r)

def error_without_debug_noise():
    r = post("/execute", "trait A { fn f(x: impl Missing); } fn main() {}")
    need(not r["success"] and "E0405" in r["stderr"] and "FATAL ERROR" not in r["stdout"] + r["stderr"], r)

def user_panic():
    r = post("/execute", 'fn main() { panic!("mine") }')
    need(not r["success"] and "mine" in r["stderr"] and CRASHED not in r["stderr"], r)

def compiler_crash():
    r = post("/execute", CRASH)
    need(not r["success"] and CRASHED in r["stderr"] and "stack backtrace" not in r["stderr"], r)

def compiler_crash_mir():
    r = post("/compile", CRASH, target="mir")
    need(not r["success"] and CRASHED in r["stderr"], r)

def infinite_loop():
    start = time.time()
    r = post("/execute", "fn main() { loop {} }")
    need(r.get("http") == 500 and "timed out" in r["error"] and time.time() - start < 40, r)

def separate_files():
    mark = 'fn main() { std::fs::write("mark", "x").unwrap(); std::thread::sleep(std::time::Duration::from_secs(3)); println!("done"); }'
    look = 'fn main() { std::thread::sleep(std::time::Duration::from_secs(1)); println!("{}", std::path::Path::new("mark").exists()); }'
    with ThreadPoolExecutor(2) as pool:
        a, b = pool.submit(post, "/execute", mark), pool.submit(post, "/execute", look)
        need(a.result()["stdout"] == "done\n", a.result())
        need(b.result()["stdout"] == "false\n", b.result())

def no_network():
    r = post("/execute", 'fn main() { println!("{}", std::net::TcpStream::connect("1.1.1.1:443").is_err()); }')
    need(r["stdout"] == "true\n", r)

def no_docker_socket():
    r = post("/execute", 'fn main() { println!("{}", std::path::Path::new("/var/run/docker.sock").exists()); }')
    need(r["stdout"] == "false\n", r)

def memory_limit():
    r = post("/execute", 'fn main() { let mut v = vec![]; loop { v.push(vec![1u8; 1 << 24]); if v.len() > 128 { println!("2 GB"); return; } } }')
    need("2 GB" not in r["stdout"], r)

def nothing_left_running():
    for _ in range(20):
        with urllib.request.urlopen(URL + "/internal/debug/tracked-containers", timeout=60) as response:
            r = response.read().decode()
        if not r.strip():
            return
        time.sleep(0.5)
    need(False, r)


TESTS = [versions, plain_program, hkt_debug, hkt_release, feature_gates,
         output("asm", "main"), output("asm", "main", "release"), output("llvm-ir", "define"),
         output("mir", "fn main"), output("hir", "I<%J>"), unit_tests, type_error, error_without_debug_noise, user_panic,
         compiler_crash, compiler_crash_mir, infinite_loop, separate_files]
if SANDBOX:
    TESTS += [no_network, no_docker_socket, memory_limit]


def run(test):
    start = time.time()
    try:
        test()
        error = None
    except Exception as e:
        error = f"{type(e).__name__}: {e}"
    print(f"{'FAIL' if error else 'ok  '} {test.__name__} ({time.time() - start:.1f}s)" + (f"\n     {error}" if error else ""), flush=True)
    return not error


with ThreadPoolExecutor(4) as pool:
    ok = list(pool.map(run, TESTS))
ok.append(run(nothing_left_running))  # must follow the others
print(f"{sum(ok)}/{len(ok)} passed")
sys.exit(not all(ok))
