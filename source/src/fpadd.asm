; ---------------------------------------------------------------------------
; fpadd.asm - add and subtract (milestone 10 step 5), in the main program
;
; FR0 = FR0 + FR1 (fp_add) or FR0 - FR1 (fp_sub), Atari BCD, as the OS's
; FADD and FSUB: the operand with the smaller exponent is shifted right a
; byte at a time and the bytes shifted out are dropped (no guard digits);
; a carry out of the top shifts the sum right a byte (the last one dropped);
; a difference that borrows is complemented and its sign flipped; then the
; result is moved left past leading zero bytes. C set on overflow. FR1 is
; left as it was (the OS's FSUB leaves it negated; nothing here relies on
; that). FPTEST.XEX checks this against the OS on the real machine.
; ---------------------------------------------------------------------------

.proc fp_sub
        lda FR1
        eor #$80
        jmp fp_add.go
.endp

.proc fp_add
        lda FR1
go      sta fpa_w               ; W = FR1 (its sign as given)
        ldx #4
c       lda FR1+1,x
        sta fpa_w+1,x
        dex
        bpl c
        lda fpa_w+1             ; W = 0: FR0 as it is
        beq ok
        lda FR0+1               ; FR0 = 0: the result is W
        beq tw
        lda fpa_w               ; the larger exponent in FR0
        and #$7F
        sta fpa_e
        lda FR0
        and #$7F
        sec
        sbc fpa_e
        bcs al
        jsr fpa_swap                ; (A = -difference)
        eor #$FF
        adc #1
al      cmp #5                  ; W shifted right that many bytes
        bcs ok                  ; (5 or more: nothing of it is left)
        tay
        beq ad
sr      ldx #4
s1      lda fpa_w,x
        sta fpa_w+1,x
        dex
        bne s1
        lda #0
        sta fpa_w+1
        dey
        bne sr
ad      lda FR0
        eor fpa_w
        bmi sub
        sed                     ; same signs: add
        clc
        ldx #4
a1      lda FR0+1,x
        adc fpa_w+1,x
        sta FR0+1,x
        dex
        bpl a1
        cld
        bcc ok
        ldx #4                  ; a carry: shift right, 01 in front
a2      lda FR0,x
        sta FR0+1,x
        dex
        bne a2
        lda #1
        sta FR0+1
        lda FR0
        and #$7F
        cmp #$70
        bcs ov
        inc FR0
ok      clc
        rts
ov      sec
        rts
tw      ldx #5                  ; FR0 = W
t1      lda fpa_w,x
        sta FR0,x
        dex
        bpl t1
        clc
        rts
sub     sed                     ; signs differ: FR0 - W
        sec
        ldx #4
b1      lda FR0+1,x
        sbc fpa_w+1,x
        sta FR0+1,x
        dex
        bpl b1
        bcs nm
        sec                     ; it borrowed: 0 - it, the other sign
        ldx #4
b2      lda #0
        sbc FR0+1,x
        sta FR0+1,x
        dex
        bpl b2
        lda FR0
        eor #$80
        sta FR0
nm      cld
        ldy #5                  ; leading zero bytes out
n1      lda FR0+1
        bne ok
        dey
        beq zero
        ldx #0
n2      lda FR0+2,x
        sta FR0+1,x
        inx
        cpx #4
        bne n2
        lda #0
        sta FR0+5
        lda FR0
        and #$7F
        beq zero
        dec FR0
        jmp n1
zero    lda #0
        ldx #5
z1      sta FR0,x
        dex
        bpl z1
        clc
        rts
.endp

; fpa_swap: FR0 <-> W (keeps A)
.proc fpa_swap
        pha
        ldx #5
s       lda FR0,x
        ldy fpa_w,x
        sta fpa_w,x
        sty FR0,x
        dex
        bpl s
        pla
        rts
.endp
