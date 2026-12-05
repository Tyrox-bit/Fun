"""Statistical test of the layout algorithm (Python mirror). python3 tools/sim/run_tests.py [seedsPerCase]"""
import sys, time, collections
sys.path.insert(0, __import__("os").path.dirname(__file__))
import layout_sim as S

N = int(sys.argv[1]) if len(sys.argv) > 1 else 10
LEVELS = [l["id"] for l in S.LEVELS["levels"]]
cases = [(lv, "Medium", "Normal", 1) for lv in LEVELS]
cases += [(lv, "Small", "Nightmare", 1) for lv in LEVELS]
cases += [(lv, "Large", "Easy", 4) for lv in LEVELS]
if "--huge" in sys.argv:
    cases += [(lv, "Huge", "Hard", 4) for lv in LEVELS]
total_fail = 0
for (lv, size, diff, pl) in cases:
    t0 = time.time()
    attempts_hist = collections.Counter()
    errs = collections.Counter()
    fails = 0
    sigs = set()
    stat_acc = collections.defaultdict(list)
    for i in range(N):
        seed = 1000 + i * 7919
        lay, res, attempts = S.generate(lv, seed, size, diff, pl)
        for (a, e) in attempts:
            for (code, msg) in e:
                errs[code] += 1
        if lay is None:
            fails += 1
            continue
        attempts_hist[len(attempts)] += 1
        sigs.add(S.layout_signature(lay))
        for k in ("cells", "loops", "maxBranchDepth", "deadEnds", "sightlines", "longestRun", "lootSlots", "hideSlots"):
            stat_acc[k].append(res["stats"].get(k, 0))
    total_fail += fails
    dt = (time.time() - t0) / N
    avg = {k: round(sum(v) / len(v), 1) for k, v in stat_acc.items() if v}
    print(f"{lv:12s} {size:6s} {diff:9s} p{pl}: fail {fails}/{N} attempts {dict(attempts_hist)} unique {len(sigs)} {dt:.2f}s/map")
    print("     stats", avg)
    if errs:
        print("     errors seen in attempts:", dict(errs.most_common(8)))
# determinism
a, ra, _ = S.generate("Arrival", 424242)
assert a is not None
b, rb, _ = S.generate("Arrival", 424242)
print("deterministic:", S.layout_signature(a) == S.layout_signature(b))
print("TOTAL FAILED MAPS:", total_fail)
