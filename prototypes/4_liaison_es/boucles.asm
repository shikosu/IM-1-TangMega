        .org 0x0000
        LI   R4, 0xF0A0
        LI   R5, 0xF000
        LI   R2, 0x0F00
        LI   R3, 0xF0F0
        LLI  R7, 5
w1:     LW   R1, 0(R3)
        AND  R1, R1, R7
        CMP  R1, R7
        BNE  w1
        LI   R7, 0x0100
w2:     LW   R1, 1(R4)
        AND  R1, R1, R7
        BEQ  w2
        SW   R0, 8(R4)
        LW   R1, 5(R4)
        SW   R0, 0(R2)          ; marque 0
; 1. copie de 2000 mots VRAM -> VRAM (defilement d'un ecran de texte)
        LI   R3, 0x8000
        LI   R7, 0x8050
        LI   R6, 2000
b1:     LW   R1, 0(R7)
        SW   R1, 0(R3)
        ADDI R7, R7, 1
        ADDI R3, R3, 1
        ADDI R6, R6, -1
        BNE  b1
        LW   R1, 5(R4)          ; attend que tout soit parti
        SW   R0, 1(R2)
; 2. copie de 2000 mots RAM -> fenetre 0xE000 (chargement d'une image dans la carte graphique)
        LI   R3, 0x2000
        LI   R7, 0xE000
        LI   R6, 2000
b2:     LW   R1, 0(R3)
        SW   R1, 0(R7)
        ADDI R3, R3, 1
        ADDI R7, R7, 1
        ADDI R6, R6, -1
        BNE  b2
        LW   R1, 5(R4)
        SW   R0, 2(R2)
; 3. 500 lectures de KBD_STATUS (attente d'une touche)
        LI   R6, 500
b3:     LW   R1, 0(R5)
        ADDI R6, R6, -1
        BNE  b3
        SW   R0, 3(R2)
; 4. relecture de 500 mots de la fenetre 0xE000
        LI   R7, 0xE000
        LI   R6, 500
b4:     LW   R1, 0(R7)
        ADDI R7, R7, 1
        ADDI R6, R6, -1
        BNE  b4
        SW   R0, 4(R2)
        HALT
