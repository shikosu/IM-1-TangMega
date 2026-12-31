#!/usr/bin/env python3
# Le banc sait-il voir des fautes ? Une copie du cache par mutant (UNE faute), graines jouees une a une jusqu'a la premiere FAUTE.
# usage : [GPU=dossier] python3 mutants.py [noms...]   ; GRAINES=30 CYCLES=30000 par defaut.
import os, re, shutil, subprocess, sys
ICI = os.path.dirname(os.path.abspath(__file__))
GPU = os.path.abspath(os.environ.get("GPU", os.path.join(ICI, "..", "..")))
GRAINES, CYCLES = int(os.environ.get("GRAINES", 30)), os.environ.get("CYCLES", "30000")
M, E = "memc_gfx.v", "ecr_diff.v"
MUTANTS = [
 ("M1", M, "place de la file wq : un de trop", "(wqn <= 3'd1) & (vqn <= 3'd1)", "(wqn <= 3'd2) & (vqn <= 3'd2)"),
 ("M2", M, "une lecture n'attend pas le dernier mot ecrit", "(vqn == 0) & ~w1 & ~w2;", "(vqn == 0) & ~w1;"),
 ("M3", M, "une ecriture n'attend pas les lectures en cours", "gw ? (rdo == 10'd0 && place_w)", "gw ? (place_w)"),
 ("M4", M, "T non jete quand X modifie le meme ensemble", "((x_go & (xs == ts)) |", "("),
 ("M5", M, "ligne attendue par la sortie evincable", "lk0 = fer0 | (e0[TW+18] & (|pin0)), lk1 = fer1 | (e1[TW+18] & (|pin1));", "lk0 = fer0, lk1 = fer1;"),
 ("M6", M, "ligne en remplissage evincable", "lk0 = fer0 | (e0[TW+18] & (|pin0)), lk1 = fer1 | (e1[TW+18] & (|pin1));", "lk0 = (e0[TW+18] & (|pin0)), lk1 = (e1[TW+18] & (|pin1));"),
 ("M7", M, "le remplissage ecrase les demi-mots ecrits", "a_be = ~(vh[0] ? e1[TW +: 16] : e0[TW +: 16]);", "a_be = 16'hFFFF;"),
 ("M8", M, "ligne partielle jugee bonne a tort", "(besoin & ~eD) == 16'd0", "(besoin & eD) != 16'd0"),
 ("M9", M, "le balayage ne recopie pas les lignes modifiees", "sc_wb = (op == O_SC) & hit & (|eD);", "sc_wb = 1'b0;"),
 ("M10", M, "ligne sale partielle evincee sans recopie", "besB  = (neuf & v_sale) | sc_wb;", "besB  = (neuf & v_sale & ev[TW+17]) | sc_wb;"),
 ("M11", M, "masque de fin de l'ecriture constante oublie", "& ~(ff_n ? (16'd2 << {rl_n, 1'b0}) : 16'd0);", ";"),
 ("M12", M, "ligne constante partielle envoyee entiere", "byp  = (op == O_FL) & ~hit & ~f_part0;", "byp  = (op == O_FL) & ~hit;"),
 ("M13", M, "remplissage non note (bit P)", "if (rempl) tn[TW+16] = 1'b1;", ""),
 ("M14", M, "commande de lecture perdue sous contre-pression", "((besB | byp | rempl | (op == O_SC)) & ~y_fin)", "((besB | byp | (op == O_SC)) & ~y_fin)"),
 ("E1", E, "une lecture double une ecriture a la meme adresse", "if (qv[i] && qa[i] == i_a) memes = 1;", "if (qv[i] && qa[i] == i_a) memes = 0;"),
 ("E2", E, "file d'ecriture pleine acceptee", "i_we ? (n != N) : (s_le & libre)", "i_we ? 1'b1 : (s_le & libre)"),
 ("E3", E, "etage d'entree : toujours pret", "assign i_r = ~fn[1];", "assign i_r = 1'b1;"),
 ("E4", E, "jamais de vidage sur conflit d'adresse", "(vid | (lec & memes) | (~lec & cal[4]))", "(vid | (~lec & cal[4]))"),
 ("E5", E, "masque perdu dans la file", "qd[w] <= {i_m, i_d};", "qd[w] <= {16'd0, i_d};"),
 ("E6", E, "donnee decalee d'une entree a la sortie", "{o_m, o_d} <= qd[r];", "{o_m, o_d} <= qd[r + 1'b1];"),
]
# Code modifie depuis be76b25 : autres formes des memes fautes. On applique la premiere qui se trouve exactement une fois.
VARIANTES = {
 "M1": [("~|wqn[3:2] & ~|vqn[3:2];", "(wqn <= 4'd5) & (vqn <= 4'd5);")],
 "M2": [("(vqn == 0) & ~w1 & ~w2 & ~w3;", "(vqn == 0) & ~w1 & ~w2;")],
 "M3": [("(p_w ? (rdo == 10'd0 && place_w) : 1'b1)", "(p_w ? (place_w) : 1'b1)"), ("(rdo == 10'd0 && place_w && vq_fini)", "(place_w && vq_fini)"), ("(rdo[9:1] == 9'd0) & (~rdo[0] | lv) & place_w", "place_w")],
 "M4": [("(tv & x_go & (xs == ts))", "1'b0")],
 "M8": [("((besoin & ~e0[TW +: 16]) == 16'd0), ok1 = e1[TW+17] | ((besoin & ~e1[TW +: 16]) == 16'd0)", "((besoin & e0[TW +: 16]) != 16'd0), ok1 = e1[TW+17] | ((besoin & e1[TW +: 16]) != 16'd0)")],
 # 3e tour de frequence (30/12/2026) : decisions calculees un etage plus tot
 "M5": [("lk0_n = tl0[TW+18] & (tl0[TW+16] | (|pin0_n)), lk1_n = tl1[TW+18] & (tl1[TW+16] | (|pin1_n));", "lk0_n = tl0[TW+18] & tl0[TW+16], lk1_n = tl1[TW+18] & tl1[TW+16];")],
 "M6": [("lk0_n = tl0[TW+18] & (tl0[TW+16] | (|pin0_n)), lk1_n = tl1[TW+18] & (tl1[TW+16] | (|pin1_n));", "lk0_n = tl0[TW+18] & (|pin0_n), lk1_n = tl1[TW+18] & (|pin1_n);")],
 "M9": [("sc_wb = (op == O_SC) & (h1 ? sal1 : (h0 & sal0));", "sc_wb = 1'b0;")],
 "M14": [("gel  = opx & (~y_fin | b_pre);", "gel  = opx & ~rempl & (~y_fin | b_pre);")],
 "N1": [("if (p_libre) begin p_c <= gp;", "begin p_c <= gp;")],
 "E1": [("wire memes = |mm;", "wire memes = 1'b0;")],
 "E3": [("assign i_r = ~kv;", "assign i_r = 1'b1;")],
}
# mutants propres aux registres ajoutes ensuite (non applicables a be76b25)
MUTANTS += [
 ("N1", M, "registre du choix du client jamais fige", "if (~p_v) begin p_c <= gp;", "begin p_c <= gp;"),
 ("N2", E, "adresse comparee un cycle trop tard (ligne entrante)", "(met && w == i) ? (i_an == i_a) :", "(met && w == i) ? 1'b0 :"),
]
w = os.path.join(ICI, "w", "mut")
res = []
for nom, fic, desc, avant, apres in MUTANTS:
    if len(sys.argv) > 1 and nom not in sys.argv[1:]: continue
    d = os.path.join(w, nom); os.makedirs(os.path.join(d, "sim"), exist_ok=True)
    for f in (M, E): shutil.copy(os.path.join(GPU, f), d)
    mod = os.path.join(GPU, "sim", "ddr_modele.v")
    if not os.path.exists(mod): mod = os.path.join(ICI, "..", "ddr_modele.v")
    shutil.copy(mod, os.path.join(d, "sim"))
    src = open(os.path.join(d, fic), encoding="utf-8").read()
    formes = [(av, ap) for av, ap in [(avant, apres)] + VARIANTES.get(nom, []) if src.count(av) == 1]
    if not formes:
        res.append((nom, fic, desc, "NON APPLICABLE")); print(res[-1], flush=True); continue
    open(os.path.join(d, fic), "w", encoding="utf-8").write(src.replace(*formes[0]))
    vvp = os.path.join(d, "tb.vvp")
    prof = []
    for f in ("wq", "vq"):
        t = re.search(f + r"_l *\[0:(\d+)\]", open(os.path.join(GPU, M), encoding="utf-8").read())
        prof.append("-DP_%s=%d" % (f.upper(), int(t.group(1)) + 1 if t else 4))
    c = subprocess.run(["iverilog", "-g2012", "-DIM1_SIM", *prof, "-DLSV=" + os.environ.get("LSV", "8"), "-o", vvp, os.path.join(ICI, "tb_attaque.v"),
                        os.path.join(d, M), os.path.join(d, E), os.path.join(d, "sim", "ddr_modele.v")], capture_output=True, text=True)
    if c.returncode:
        res.append((nom, fic, desc, "NE COMPILE PAS : " + c.stderr[:200])); print(res[-1], flush=True); continue
    verdict = "SURVIT (%d graines)" % GRAINES
    lat = ["", "+latl=1 +lign=1 +lige=1 +tref=1", "+latl=400 +lign=12", "+latl=30 +lign=60 +lige=90 +tref=250", "+latl=60 +cpup=20 +gpa=3 +hach=1", "+latl=150 +lign=40 +cpup=1 +gpa=1"]
    for g in range(1, GRAINES + 1):
        try:
            r = subprocess.run(["vvp", "-n", vvp, "+graine=%d" % g, "+cycles=" + CYCLES, "+stop=1"] + lat[g % 6].split(), capture_output=True, text=True, timeout=120).stdout
        except subprocess.TimeoutExpired:
            verdict = "tue : graine %d, simulation bloquee (120 s)" % g; break
        f = [l for l in r.splitlines() if l.startswith("FAUTE")]
        if f or "RESULTAT OK" not in r:
            verdict = "tue : graine %d, %s" % (g, f[0].split(":", 1)[1].split(";")[0].strip() if f else "pas de resultat"); break
    res.append((nom, fic, desc, verdict)); print(res[-1], flush=True)
print()
for nom, fic, desc, v in res: print("%-4s %-11s %-52s %s" % (nom, fic, desc, v))
print("tues : %d / %d applicables" % (sum(v.startswith("tue") for *_, v in res), sum(v != "NON APPLICABLE" for *_, v in res)))
