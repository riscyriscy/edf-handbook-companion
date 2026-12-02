#!/usr/bin/env python3
"""Check the pin and clock settings of a compiled device tree for clashes between enabled nodes.

Usage: check-pins-clocks.py <file.dtb>
It reports four kinds of failure:
  1. a node that selects a pin state while the pin controller node is disabled
     (the SoC file of linux-xlnx leaves the controller disabled and the board file enables it),
  2. a MIO pin that two enabled nodes name in their pin states,
  3. a pin group that two enabled nodes name in their pin states,
  4. a clock that two enabled nodes assign different rates through assigned-clocks.
It reads the DTB through 'dtc -I dtb -O dts', so it works on any host with dtc on the PATH.
Exit status: number of failed checks.
"""
import re, subprocess, sys, collections

class Node:
    def __init__(self, name, parent):
        self.name, self.parent, self.props, self.kids = name, parent, {}, []
    def path(self):
        return self.parent.path().rstrip("/") + "/" + self.name if self.parent else "/"

def parse(dts):
    root = Node("", None); cur = root
    for line in dts.splitlines():
        s = line.strip()
        if s.endswith("{"):
            n = Node(s[:-1].strip(), cur); cur.kids.append(n); cur = n
        elif s == "};":
            cur = cur.parent if cur.parent else cur
        elif s and not s.startswith(("/dts-v1/", "//")):
            m = re.match(r"([\w,.+#-]+)(?: = (.*))?;$", s)
            if m: cur.props[m.group(1)] = m.group(2) or ""
    return root

def walk(n):
    yield n
    for k in n.kids: yield from walk(k)

def nums(v): return [int(x, 16) for x in re.findall(r"0x[0-9a-fA-F]+", v or "")]
def strs(v): return re.findall(r'"([^"]*)"', v or "")
def enabled(n):
    return all(strs(a.props.get("status", '"okay"'))[0] in ("okay", "ok") for a in anc(n))
def anc(n):
    while n is not None:
        yield n; n = n.parent

def main():
    dtb = sys.argv[1]
    dts = subprocess.run(["dtc", "-q", "-I", "dtb", "-O", "dts", dtb], capture_output=True, text=True, check=True).stdout
    root = parse(dts)
    nodes = list(walk(root))
    ph = {nums(n.props["phandle"])[0]: n for n in nodes if "phandle" in n.props}
    fail = 0; pins = collections.defaultdict(set); groups = collections.defaultdict(set)
    users = [n for n in nodes if "pinctrl-0" in n.props and enabled(n)]
    for u in users:
        for h in nums(u.props["pinctrl-0"]):
            st = ph.get(h)
            if st is None: print("FAIL %s: pinctrl-0 names phandle 0x%x that does not exist" % (u.path(), h)); fail += 1; continue
            ctl = st.parent
            if not enabled(ctl):
                print("FAIL %s: pin controller %s is disabled" % (u.path(), ctl.path())); fail += 1
            for k in walk(st):
                for p in strs(k.props.get("pins")): pins[p].add(u.path())
                for g in strs(k.props.get("groups")): groups[g].add(u.path())
    print("pin states: %d consumers, %d pins, %d groups" % (len(users), len(pins), len(groups)))
    for kind, table in (("pin", pins), ("group", groups)):
        for name, who in sorted(table.items()):
            if len(who) > 1:
                print("FAIL %s %s is used by %s" % (kind, name, " and ".join(sorted(who)))); fail += 1
    rates = collections.defaultdict(dict)
    for n in nodes:
        if "assigned-clocks" in n.props and enabled(n):
            c = nums(n.props["assigned-clocks"]); r = nums(n.props.get("assigned-clock-rates"))
            for i in range(0, len(c) - 1, 2):
                if i // 2 < len(r) and r[i // 2]:
                    rates[(c[i], c[i + 1])][n.path()] = r[i // 2]
    for (prov, cid), who in sorted(rates.items()):
        prov_name = ph[prov].path() if prov in ph else "0x%x" % prov
        if len(set(who.values())) > 1:
            print("FAIL clock %s id %d is assigned %s" % (prov_name, cid, ", ".join("%d Hz by %s" % (v, k) for k, v in sorted(who.items())))); fail += 1
        else:
            print("PASS clock %s id %d: %d Hz from %d node(s)" % (prov_name, cid, next(iter(who.values())), len(who)))
    print("failures: %d" % fail)
    return fail

if __name__ == "__main__":
    sys.exit(main())
