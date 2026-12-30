        .org 0x0000
        LI   R5, 0xF080
        LI   R2, 0x0F00
        LI   R3, 0xF0F0
        LLI  R7, 1
w1:     LW   R1, 0(R3)
        AND  R1, R1, R7
        BEQ  w1
        LLI  R4, 0
        LLI  R6, 64
        LLI  R3, 0
; pour k = 0..63 : DSK_PTR = k, lire DSK_DATA tout de suite : attendu 0xA500 + k
bcl:    SW   R4, 6(R5)
        LW   R1, 5(R5)
        SW   R1, 0(R2)
        ADDI R2, R2, 1
        ADDI R4, R4, 3
        ADDI R6, R6, -1
        BNE  bcl
        HALT
