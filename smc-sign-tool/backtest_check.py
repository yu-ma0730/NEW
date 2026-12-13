"""Pine 版サインツールと同じロジックの検証用（足の確定時点の情報だけを使う）"""
import json, sys
import numpy as np

def load(path):
    d = json.load(open(path))["chart"]["result"][0]
    q = d["indicators"]["quote"][0]
    o, h, l, c = (np.array(q[k], dtype=float) for k in ("open", "high", "low", "close"))
    m = ~(np.isnan(o) | np.isnan(h) | np.isnan(l) | np.isnan(c))
    return o[m], h[m], l[m], c[m]

def atr(h, l, c, n=14):
    tr = np.maximum(h - l, np.maximum(abs(h - np.roll(c, 1)), abs(l - np.roll(c, 1))))
    tr[0] = h[0] - l[0]
    out = np.zeros_like(tr); out[0] = tr[0]
    for i in range(1, len(tr)):
        out[i] = (out[i-1] * (n-1) + tr[i]) / n
    return out

def run(o, h, l, c, swing=5, mom=2.0, minrr=2.0, fixedrr=3.0, use_fvg=True, use_lg=True, tpmode="swing", expiry=200, confirm_win=50):
    n = len(c); a = atr(h, l, c); body = abs(c - o)
    lastSH = lastSL = None; shBroken = slBroken = True; trend = 0
    zones = []  # dict(dir, top, bot, born, confirmed, used)
    sigs = []
    for t in range(swing*2+5, n):
        p = t - swing  # pivot confirmed at t
        if h[p] == h[p-swing:p+swing+1].max() and h[p] > h[p-swing:p].max():
            lastSH, shBroken = h[p], False
        if l[p] == l[p-swing:p+swing+1].min() and l[p] < l[p-swing:p].min():
            lastSL, slBroken = l[p], False
        brk_up = lastSH is not None and not shBroken and c[t] > lastSH
        brk_dn = lastSL is not None and not slBroken and c[t] < lastSL
        if brk_up:
            shBroken = True; trend = 1
            for z in zones:
                if z["dir"] == 1 and not z["confirmed"] and t - z["born"] <= confirm_win: z["confirmed"] = True
        if brk_dn:
            slBroken = True; trend = -1
            for z in zones:
                if z["dir"] == -1 and not z["confirmed"] and t - z["born"] <= confirm_win: z["confirmed"] = True
        # new zones
        prevmax = body[t-3:t].max()
        if body[t] >= mom * prevmax and prevmax > 0:
            d = 1 if c[t] > o[t] else -1
            zones.append(dict(dir=d, top=h[t-1], bot=l[t-1], born=t, confirmed=False, used=False))
        if use_fvg:
            pm = body[t-4:t-1].max()
            if pm > 0 and body[t-1] >= mom * pm:
                if c[t-1] > o[t-1] and l[t] > h[t-2]:
                    zones.append(dict(dir=1, top=l[t], bot=h[t-2], born=t, confirmed=False, used=False))
                if c[t-1] < o[t-1] and h[t] < l[t-2]:
                    zones.append(dict(dir=-1, top=l[t-2], bot=h[t], born=t, confirmed=False, used=False))
        # invalidate
        keep = []
        for z in zones:
            if t - z["born"] > expiry: continue
            if z["dir"] == 1 and c[t] < z["bot"]: continue
            if z["dir"] == -1 and c[t] > z["top"]: continue
            keep.append(z)
        zones = keep
        buf = 0.1 * a[t]
        def target(d, entry, risk):
            if tpmode == "swing":
                if d == 1 and lastSH is not None and lastSH > entry:
                    tp = lastSH - buf
                elif d == -1 and lastSL is not None and lastSL < entry:
                    tp = lastSL + buf
                else:
                    tp = entry + d * risk * fixedrr
            else:
                tp = entry + d * risk * fixedrr
            return tp
        fired = False
        for z in zones:
            if fired or z["used"] or not z["confirmed"] or z["born"] == t: continue
            if z["dir"] == 1 and trend == 1 and l[t] <= z["top"] and c[t] > z["top"] and c[t] > o[t]:
                entry = c[t]; sl = min(z["bot"], l[t]) - buf; risk = entry - sl
                tp = target(1, entry, risk); rr = (tp - entry) / risk
                z["used"] = True
                if rr >= minrr: sigs.append((t, 1, entry, sl, tp, "zone")); fired = True
            elif z["dir"] == -1 and trend == -1 and h[t] >= z["bot"] and c[t] < z["bot"] and c[t] < o[t]:
                entry = c[t]; sl = max(z["top"], h[t]) + buf; risk = sl - entry
                tp = target(-1, entry, risk); rr = (entry - tp) / risk
                z["used"] = True
                if rr >= minrr: sigs.append((t, -1, entry, sl, tp, "zone")); fired = True
        if use_lg and not fired:
            if lastSL is not None and not slBroken and l[t] < lastSL and c[t] > lastSL:
                entry = c[t]; sl = l[t] - buf; risk = entry - sl
                tp = entry + risk * 2.0
                sigs.append((t, 1, entry, sl, tp, "lg")); slBroken = True
            elif lastSH is not None and not shBroken and h[t] > lastSH and c[t] < lastSH:
                entry = c[t]; sl = h[t] + buf; risk = sl - entry
                tp = entry - risk * 2.0
                sigs.append((t, -1, entry, sl, tp, "lg")); shBroken = True
    return sigs

def evaluate(sigs, h, l):
    res = {}
    for t, d, e, sl, tp, kind in sigs:
        rr = abs(tp - e) / abs(e - sl); out = 0.0
        for k in range(t+1, len(h)):
            hit_sl = l[k] <= sl if d == 1 else h[k] >= sl
            hit_tp = h[k] >= tp if d == 1 else l[k] <= tp
            if hit_sl: out = -1.0; break   # 同じ足で両方なら損切り扱い（厳しめ）
            if hit_tp: out = rr; break
        else:
            continue
        res.setdefault(kind, []).append(out)
    return res

if __name__ == "__main__":
    o, h, l, c = load(sys.argv[1])
    print(sys.argv[1].split("/")[-1], "bars", len(c))
    for kw in [dict(), dict(use_fvg=False), dict(tpmode="fixed", fixedrr=2.0), dict(minrr=3.0)]:
        sigs = run(o, h, l, c, **kw)
        r = evaluate(sigs, h, l)
        for kind, v in r.items():
            v = np.array(v)
            print(f"  {str(kw):45s} {kind:4s} n={len(v):4d} win={np.mean(v>0)*100:5.1f}% avgR={v.mean():+.3f} totalR={v.sum():+.1f}")
