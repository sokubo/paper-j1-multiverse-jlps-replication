# j1_gac_check.py (2026-12-01; paper v1.4) -- independent check of the admissible adjustment sets of the J1 candidate graphs
# W1-W8 (and three variants) with the generalized adjustment criterion (Perkovic et al. 2018; DAG case) via networkx d-separation.
# Reproduces the dagmv sets of W1-W5 in results/j1_validity.csv. Usage: python3 j1_gac_check.py ../results/j1_validity.csv [out.csv]
# (2026-12-01, check A2 R5) With a second argument it writes the specification-to-validity map of W1-W8 (and the variants)
# for the archive, e.g. ../results/j1_validity_v14.csv (data-independent: one row per control set, TRUE/FALSE per graph).
# (2026-12-02) Runs with networkx 2.4 or later (is_d_separator from 3.3, d_separated before). The first argument is only
# compared with the result: the dagmv map of the synthetic run, synthetic_out/j1_validity.csv, is byte-identical to that
# of the real data, and the release check regenerates the map from the clean-copy synthetic run.
"""Independent check of adjustment-set validity (generalized adjustment criterion, DAG case; Perkovic et al. 2018)
for the J1 candidate graphs, using networkx d-separation. C (parental education, sex, age, survey year) is always in S."""
import itertools, csv, sys
import networkx as nx
_dsep = getattr(nx, "is_d_separator", None) or nx.d_separated   # networkx >= 3.3 / 2.4-3.4 (same arguments: G, x, y, z)

def dag(grade, marriage):
    G = nx.DiGraph()
    base = [("C", "E"), ("C", "Y"), ("C", "Gs"), ("Gs", "E"), ("E", "Y")]
    for m in ("occ", "firm", "regular"):
        base += [("E", m), (m, "Y"), ("C", m)]
    G.add_edges_from(base)
    if marriage == "collider": G.add_edges_from([("E", "married"), ("Y", "married")])
    else: G.add_edges_from([("married", "Y")])
    latent = {"Gs"}
    if grade == "confounder_exact":       # W1/W2: (a) Gs->Y and R = Gs (observed)
        G.add_edge("Gs", "Y"); G = nx.relabel_nodes(G, {"Gs": "grades"}); latent = set()
    elif grade == "descendant":           # W3/W4: no (a); Gs->R, E->R, Y->R
        G.add_edges_from([("Gs", "grades"), ("E", "grades"), ("Y", "grades")])
    elif grade == "mixed":                # W5: (a) and (b)
        G.add_edges_from([("Gs", "Y"), ("Gs", "grades"), ("E", "grades"), ("Y", "grades")])
    elif grade == "noisy_proxy":          # W8: (a), R = Gs + error, no contamination
        G.add_edges_from([("Gs", "Y"), ("Gs", "grades")])
    elif grade == "irrelevant":           # W6/W7: no (a), no contamination (R = noisy measure of Gs)
        G.add_edges_from([("Gs", "grades")])
    elif grade == "irrelevant_ER":        # variant: no (a), contamination by education only (E->R)
        G.add_edges_from([("Gs", "grades"), ("E", "grades")])
    elif grade == "descendant_YR":        # variant: no (a), contamination by income only (Y->R)
        G.add_edges_from([("Gs", "grades"), ("Y", "grades")])
    elif grade == "descendant_MR":        # variant: no (a), contamination by a mediator only (occ->R)
        G.add_edges_from([("Gs", "grades"), ("occ", "grades")])
    return G, latent

def valid(G, latent, S, X="E", Y="Y"):
    if latent & S: return False
    # proper causal paths X -> ... -> Y; forbidden = descendants of nodes (other than X) on them
    on_path = set()
    for p in nx.all_simple_paths(G, X, Y): on_path |= set(p[1:])
    forb = set()
    for w in on_path: forb |= {w} | nx.descendants(G, w)
    if S & forb: return False
    # proper back-door graph: remove first edges of proper causal paths from X
    Gp = G.copy()
    for p in nx.all_simple_paths(G, X, Y):
        if Gp.has_edge(p[0], p[1]): Gp.remove_edge(p[0], p[1])
    return _dsep(Gp, {X}, {Y}, S)

contested = ["occ", "firm", "regular", "married", "grades"]
specs = []
for k in range(6):
    for comb in itertools.combinations(contested, k): specs.append(frozenset(comb))
def name(s):
    order = ["occ", "firm", "regular", "married", "grades"]
    return ";".join(c for c in order if c in s) or "(none)"
graphs = {"W1": ("confounder_exact", "collider"), "W2": ("confounder_exact", "precision"),
          "W3": ("descendant", "collider"), "W4": ("descendant", "precision"),
          "W5": ("mixed", "collider"), "W5p": ("mixed", "precision"),
          "W6": ("irrelevant", "collider"), "W7": ("irrelevant", "precision"),
          "W8": ("noisy_proxy", "collider"), "W8p": ("noisy_proxy", "precision"),
          "W7_ER": ("irrelevant_ER", "precision"), "W4_YR": ("descendant_YR", "precision"), "W4_MR": ("descendant_MR", "precision")}
res = {}
for g, (gr, mr) in graphs.items():
    G, lat = dag(gr, mr)
    assert nx.is_directed_acyclic_graph(G)
    res[g] = sorted(name(s) for s in specs if valid(G, lat, set(s) | {"C"}))
    print(f"{g:6s} {gr:16s} {mr:9s} n={len(res[g])}: {' | '.join(res[g])}")
# compare with the Mac's dagmv output
mac = {r["ctrl"]: r for r in csv.DictReader(open(sys.argv[1]))}
for g in ["W1", "W2", "W3", "W4", "W5"]:
    macset = sorted(c for c, r in mac.items() if r[g] == "TRUE")
    print(g, "matches dagmv:", macset == res[g])
if len(sys.argv) > 2:   # specification-to-validity map W1-W8 for the archive (check A2 R5)
    cols = list(graphs)
    with open(sys.argv[2], "w", newline="") as fh:
        w = csv.writer(fh); w.writerow(["ctrl"] + cols)
        for spec in sorted(specs, key=lambda s: (len(s), name(s))):
            w.writerow([name(spec)] + ["TRUE" if name(spec) in res[g] else "FALSE" for g in cols])
    print("written", sys.argv[2])
