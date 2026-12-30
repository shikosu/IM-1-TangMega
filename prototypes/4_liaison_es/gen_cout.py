# genere cout.asm : series deroulees d'acces, separees par des marqueurs (SW en 0x0F00 + k) dates par le banc
L=[]
a=L.append
a(".org 0x0000")
a("        LI   R4, 0xF0A0"); a("        LI   R5, 0xF090"); a("        LI   R2, 0x0F00"); a("        LI   R3, 0xF0F0"); a("        LLI  R7, 5")
a("w1:     LW   R1, 0(R3)"); a("        AND  R1, R1, R7"); a("        CMP  R1, R7"); a("        BNE  w1")
a("        LI   R7, 0x0100")
a("w2:     LW   R1, 1(R4)"); a("        AND  R1, R1, R7"); a("        BEQ  w2")
a("        LI   R6, 0xE000"); a("        LI   R3, 0x1234"); a("        SW   R0, 8(R4)"); a("        LW   R1, 5(R4)")
k=0
def marq():
    global k
    a(f"        SW   R0, {k}(R2)"); k+=1
def serie(n, ins, fin=()):
    for _ in range(n): a("        "+ins)
    for f in fin: a("        "+f)
    marq()
marq()
serie(16,"LW   R1, 0(R2)")                              # 1 RAM
serie(16,"LW   R1, 0(R5)")                              # 2 lecture E/S
serie(16,"SW   R3, 0(R5)")                              # 3 ecriture E/S
serie(16,"LW   R1, 5(R4)")                              # 4 lecture GPU, registre du domaine du bus
serie(16,"LW   R1, 1(R4)")                              # 5 lecture GPU, registre du coeur (GFX_STAT)
serie(8, "SW   R3, 5(R4)")                              # 6 8 ecritures postees (FIFO vide au depart)
serie(0, "", ("LW   R1, 5(R4)",))                       # 7 vidange + lecture
serie(64,"SW   R3, 5(R4)")                              # 8 64 ecritures de suite
serie(0, "", ("LW   R1, 5(R4)",))                       # 9 vidange
serie(16,"LW   R1, 0(R6)")                              # 10 lecture fenetre 0xE000
serie(64,"SW   R3, 0(R6)")                              # 11 ecritures fenetre
serie(0, "", ("LW   R1, 0(R6)",))                       # 12 vidange + lecture
a("        HALT")
open("cout.asm","w").write("\n".join(L)+"\n")
