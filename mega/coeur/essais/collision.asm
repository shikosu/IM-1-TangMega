; =============================================================================
;  collision.asm : une instruction est lue PENDANT qu'un SW ecrit dans le meme groupe de 16 mots de la RAM
;  Regle de la puce (UG300, p. 6 et 24) : un port ne doit pas lire pendant que l'autre ecrit a la meme adresse, prise sur les bits [13:4].
;  La RAM du CPU est faite de blocs 16K x 1 : ces bits y designent un groupe de 16 mots. fs_diag15 ne provoque jamais ce cas (son code est loin).
;
;  Le CPU lit une instruction par cycle ; un SW ecrit au front ou la 3e instruction suivante est lue. Chaque essai fabrique donc ce code :
;       r-3 : SW R4, 0(R2)      ecrit D dans la case w du groupe
;       r-2 : NOP
;       r-1 : NOP
;       r   : LLI R3, ii  ou  LUI R3, ii        lue pendant l'ecriture : si un bit est mal lu, R3 est faux
;       r+1 : JALR R0, R7, 0                    retour
;  pour les 16 places r et toutes les places w sauf r-2 a r+1 (mots encore a executer apres le SW). Moitie 0 : w dans le groupe du code.
;  Moitie 1 : w a la meme place 0x4000 plus loin (autres blocs, memes bits [13:4]).
;  Fautes comptees : I = instruction mal lue ; E = case ecrite fausse ; V = case voisine changee.
;  D vaut tour a tour l'inverse de l'instruction lue, l'instruction elle-meme, une valeur au hasard, 0000 ou FFFF ; les voisines valent l'inverse de D.
;  Attendu : I=0000 E=0000 V=0000 a chaque ligne, puis « fin : JUSTE ». Si l'affichage s'arrete avant « fin », le CPU a execute un mot faux : c'est aussi une faute.
;  Lancer, depuis coeurs/ : python3 outils/im1send.py ../mega/coeur/essais/collision.asm --follow
; =============================================================================
.org 0x1100
.equ REF, 0x4400                ; 64 mots : ce que la RAM doit contenir (48 autour du code, 16 de la moitie 1)
.equ NPASSE, 64                 ; 4 groupes x 2 moities x 196 couples (r, w) = 1 568 essais par passe, 100 352 en tout

        PUSH R7
        LI   R1, m_titre
        CALL ps
        LI   R1, vv
        SW   R0, 0(R1)          ; passe
        SW   R0, 1(R1)          ; I
        SW   R0, 2(R1)          ; E
        SW   R0, 3(R1)          ; V
        LI   R2, 0xACE1
        SW   R2, 4(R1)          ; hasard
lpasse: LI   R1, vv
        SW   R0, 5(R1)          ; n° du groupe
lgrp:   LI   R1, vv
        SW   R0, 6(R1)          ; moitie
lmoit:  LI   R1, vv
        SW   R0, 7(R1)          ; r
lr:     LI   R1, vv
        SW   R0, 8(R1)          ; w
lw:     LI   R1, vv
        LW   R2, 7(R1)
        LW   R3, 8(R1)
        SUB  R2, R3, R2         ; w - r
        ADDI R2, R2, 2
        LLI  R3, 4
        CMP  R2, R3
        BLTU suite              ; w de r-2 a r+1 : mot encore a executer apres le SW
        CALL essai
suite:  LI   R1, vv
        LW   R2, 8(R1)
        ADDI R2, R2, 1
        SW   R2, 8(R1)
        ADDI R2, R2, -16
        BNE  lw
        LW   R2, 7(R1)
        ADDI R2, R2, 1
        SW   R2, 7(R1)
        ADDI R2, R2, -16
        BNE  lr
        LW   R2, 6(R1)
        ADDI R2, R2, 1
        SW   R2, 6(R1)
        ADDI R2, R2, -2
        BNE  lmoit
        LW   R2, 5(R1)
        ADDI R2, R2, 1
        SW   R2, 5(R1)
        ADDI R2, R2, -4
        BNE  lgrp
        LW   R2, 0(R1)
        ADDI R2, R2, 1
        SW   R2, 0(R1)
        LLI  R3, 7              ; une ligne toutes les 8 passes
        AND  R3, R2, R3
        BNE  pasaff
        CALL bilan
pasaff: LI   R1, vv
        LW   R2, 0(R1)
        LI   R3, NPASSE
        CMP  R2, R3
        BNE  lpasse
        LW   R2, 1(R1)
        LW   R3, 2(R1)
        OR   R2, R2, R3
        LW   R3, 3(R1)
        OR   R2, R2, R3
        LI   R1, m_juste
        TST  R2
        BEQ  dire
        LI   R1, m_faux
dire:   CALL ps
        POP  R7
        RET

bilan:  PUSH R7
        LI   R1, m_p
        CALL ps
        LI   R1, vv
        LW   R1, 0(R1)
        CALL ph
        LI   R1, m_i
        CALL ps
        LI   R1, vv
        LW   R1, 1(R1)
        CALL ph
        LI   R1, m_e
        CALL ps
        LI   R1, vv
        LW   R1, 2(R1)
        CALL ph
        LI   R1, m_v
        CALL ps
        LI   R1, vv
        LW   R1, 3(R1)
        CALL ph
        LLI  R1, 13
        CALL pc
        POP  R7
        RET

; ---- un essai : vv = passe, I, E, V, hasard, groupe, moitie, r, w ; ve = instr, D, P, attendu, base, W, k ----
essai:  PUSH R7
        LI   R1, vv
        LW   R2, 4(R1)          ; hasard : x = x * 25173 + 13849
        LI   R3, 25173
        MUL  R2, R2, R3
        LI   R3, 13849
        ADD  R2, R2, R3
        SW   R2, 4(R1)
        SRLI R3, R2, 7          ; instruction lue pendant l'ecriture : 46ii (LLI R3) ou 56ii (LUI R3)
        LLI  R4, 0xFF
        AND  R3, R3, R4         ; ii
        MOV  R5, R3             ; attendu dans R3 : 00ii
        TST  R2
        LI   R4, 0x4600
        BGE  e_lli              ; bit 15 du hasard : LLI ou LUI (LI ne change pas les drapeaux)
        LI   R4, 0x5600
        SLLI R5, R5, 8          ; attendu : ii00 (R3 vaut 0 avant)
e_lli:  OR   R3, R3, R4
        LI   R4, ve
        SW   R3, 0(R4)          ; instruction
        SW   R5, 3(R4)          ; attendu
        LW   R5, 0(R1)          ; D selon la passe
        LLI  R1, 3
        AND  R1, R5, R1
        BNE  e_d1
        ADDI R5, R0, -1
        XOR  R2, R3, R5         ; passe 0 mod 4 : inverse de l'instruction
        B    e_d
e_d1:   ADDI R1, R1, -1
        BNE  e_d2
        MOV  R2, R3             ; 1 : l'instruction elle-meme
        B    e_d
e_d2:   ADDI R1, R1, -1
        BEQ  e_d                ; 2 : hasard (deja dans R2)
        SLLI R2, R5, 13         ; 3 : 0000 ou FFFF selon le bit 2 de la passe
        SRAI R2, R2, 15
e_d:    SW   R2, 1(R4)
        ADDI R5, R0, -1
        XOR  R2, R2, R5
        SW   R2, 2(R4)          ; P = inverse de D
        LI   R1, REF            ; image attendue : 64 mots a P ...
        LLI  R3, 64
e_rp:   SW   R2, 0(R1)
        ADDI R1, R1, 1
        ADDI R3, R3, -1
        BNE  e_rp
        LI   R1, vv             ; ... et le code, de r-3 a r+1 (le groupe commence a la case 16)
        LW   R3, 7(R1)
        LI   R1, REF+13
        ADD  R1, R1, R3
        LI   R2, modele
        LW   R3, 0(R2)
        SW   R3, 0(R1)
        SW   R0, 1(R1)
        SW   R0, 2(R1)
        LW   R3, 0(R4)
        SW   R3, 3(R1)
        LW   R3, 1(R2)
        SW   R3, 4(R1)
        LI   R1, vv             ; adresses : base du groupe, case W
        LW   R2, 5(R1)
        LI   R3, tgrp
        LWX  R2, R3, R2
        SW   R2, 4(R4)          ; base
        LW   R3, 6(R1)
        SLLI R3, R3, 14
        XOR  R2, R2, R3
        LW   R3, 8(R1)
        ADD  R2, R2, R3
        SW   R2, 5(R4)          ; W
        LW   R1, 4(R4)          ; copie de l'image dans la RAM : 48 mots autour du code ...
        ADDI R1, R1, -16
        LI   R2, REF
        LLI  R3, 48
e_c1:   LW   R5, 0(R2)
        SW   R5, 0(R1)
        ADDI R1, R1, 1
        ADDI R2, R2, 1
        ADDI R3, R3, -1
        BNE  e_c1
        LW   R1, 4(R4)          ; ... et 16 mots a la meme place, 0x4000 plus loin
        LI   R3, 0x4000
        XOR  R1, R1, R3
        LLI  R3, 16
e_c2:   LW   R5, 0(R2)
        SW   R5, 0(R1)
        ADDI R1, R1, 1
        ADDI R2, R2, 1
        ADDI R3, R3, -1
        BNE  e_c2
        LI   R1, vv             ; appel du code fabrique : R2 = W, R4 = D, R3 = 0
        LW   R1, 7(R1)
        LW   R2, 4(R4)
        ADD  R1, R1, R2
        ADDI R1, R1, -3
        LW   R2, 5(R4)
        LW   R4, 1(R4)
        LLI  R3, 0
        JALR R7, R1, 0
        LI   R4, ve
        LW   R5, 3(R4)
        CMP  R3, R5
        BEQ  e_iok
        MOV  R2, R3             ; instruction mal lue
        LLI  R1, 1
        CALL faute
e_iok:  LI   R4, ve             ; l'image attendue recoit D a la case ecrite : 16 + w, ou 48 + w
        LI   R1, vv
        LW   R2, 6(R1)
        SLLI R2, R2, 5
        LW   R3, 8(R1)
        ADD  R2, R2, R3
        ADDI R2, R2, 16
        SW   R2, 6(R4)          ; k
        LI   R1, REF
        LW   R3, 1(R4)
        SWX  R3, R1, R2
        LLI  R5, 0              ; relecture des 64 mots
e_v:    LI   R4, ve
        LW   R1, 4(R4)
        LLI  R2, 48
        CMP  R5, R2
        BLTU e_v1
        LI   R2, 0x4000
        XOR  R1, R1, R2
        ADDI R1, R1, -32
e_v1:   ADDI R1, R1, -16
        LWX  R2, R1, R5         ; lu
        LI   R1, REF
        LWX  R3, R1, R5         ; attendu
        CMP  R2, R3
        BEQ  e_vok
        LLI  R1, 2
        LW   R3, 6(R4)
        CMP  R3, R5
        BEQ  e_vf
        LLI  R1, 3
e_vf:   PUSH R5
        CALL faute
        POP  R5
e_vok:  ADDI R5, R5, 1
        LLI  R1, 64
        CMP  R5, R1
        BNE  e_v
        POP  R7
        RET

; faute : R1 = genre (1 I, 2 E, 3 V), R2 = valeur lue. Compte ; affiche les 24 premieres : genre, base, moitie, r, w, instruction, D, lu
faute:  PUSH R7
        PUSH R2
        PUSH R1
        LI   R3, vv
        LWX  R4, R3, R1
        ADDI R4, R4, 1
        SWX  R4, R3, R1
        LI   R3, v_aff
        LW   R4, 0(R3)
        LLI  R5, 24
        CMP  R4, R5
        BGEU f_fin
        ADDI R4, R4, 1
        SW   R4, 0(R3)
        LI   R3, m_genre
        LWX  R1, R3, R1
        CALL pc
        LI   R1, ve
        LW   R1, 4(R1)
        CALL sph
        LI   R1, vv
        LW   R1, 6(R1)
        CALL sph
        LI   R1, vv
        LW   R1, 7(R1)
        CALL sph
        LI   R1, vv
        LW   R1, 8(R1)
        CALL sph
        LI   R1, ve
        LW   R1, 0(R1)
        CALL sph
        LI   R1, ve
        LW   R1, 1(R1)
        CALL sph
        LW   R1, 1(R6)
        CALL sph
        LLI  R1, 13
        CALL pc
f_fin:  ADDI R6, R6, 2
        POP  R7
        RET

sph:    PUSH R7
        PUSH R1
        LLI  R1, 32
        CALL pc
        POP  R1
        CALL ph
        POP  R7
        RET
pc:     PUSH R7
        LLI  R5, 0x10
        JALR R7, R5, 0
        POP  R7
        RET
ps:     PUSH R7
        LLI  R5, 0x12
        JALR R7, R5, 0
        POP  R7
        RET
ph:     PUSH R7
        LLI  R5, 0x13
        JALR R7, R5, 0
        POP  R7
        RET

modele: SW   R4, 0(R2)
        JALR R0, R7, 0
tgrp:   .word 0x2A10, 0x3550, 0x5AA0, 0x7CC0      ; debuts des groupes ; moities 1 : 6A10, 7550, 1AA0, 3CC0
m_genre: .word 0, 73, 69, 86                      ; I E V
v_aff:  .word 0
vv:     .word 0, 0, 0, 0, 0, 0, 0, 0, 0
ve:     .word 0, 0, 0, 0, 0, 0, 0
m_titre: .string "collision : lire une instruction pendant une ecriture dans le meme groupe de 16 mots\r"
m_p:    .string "passe "
m_i:    .string " I="
m_e:    .string " E="
m_v:    .string " V="
m_juste: .string "fin : JUSTE\r"
m_faux: .string "fin : FAUX\r"
