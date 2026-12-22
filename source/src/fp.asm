; ---------------------------------------------------------------------------
; fp.asm - faster floating point multiply and divide (milestone 10 step 2)
;
; The OS math pack spends about 10,000 cycles on FMUL and 17,000 on FDIV
; (most of the Speed test's 27 s). These do the same job on the same Atari
; BCD numbers (FR0 = FR0 * FR1, FR0 = FR0 / FR1; C set on overflow or a
; divide by zero) with the result truncated to ten digits, as the OS does,
; but work a whole digit at a time from tables of the operand's multiples:
; T[i] = M * i and H[i] = M * 10 * i, i = 1..9 (six BCD bytes each).
;
; Lives at $9C40-$9FFF: the OS screen's memory (BASIC on), unused while the
; program has the display. It loads there, is kept in VBXE memory (INI
; fpx_store), and is copied back when the program starts (fpx_load); quitting
; reopens E:, which clears the screen memory again.
; FR1 is left as it was. Uses FRE ($DA-$DF) and FR2 ($E6-$EB) for nothing;
; its work areas are its own.
; ---------------------------------------------------------------------------


        org FPX
        .local fpk

; fp_mul: FR0 = FR0 * FR1. The operand with fewer bytes is the multiplier;
; the other's multiples T[1..largest digit] are made, and each multiplier
; byte adds T[units] into PL and T[tens] into PH; the product is PH*10+PL.
.proc fp_mul
        lda FR0+1
        jeq zero
        lda FR1+1
        jeq zero
        lda FR0
        eor FR1
        and #$80
        sta sgn
        lda FR0                 ; exponent: EA + EB - $40 (+1 below)
        and #$7F
        sta ex
        lda FR1
        and #$7F
        clc
        adc ex
        sec
        sbc #$40
        jcc zero                ; (too small: 0)
        sta ex
        ldx #4                  ; bytes in use: the multiplier is the shorter
f0      lda FR0+1,x
        bne f1
        dex
        bne f0
f1      stx t
        ldx #4
g0      lda FR1+1,x
        bne g1
        dex
        bne g0
g1      cpx t
        bcc g2
        ldx #4                  ; FR0 multiplies, multiples of FR1
m0      lda FR0+1,x
        sta mb,x
        lda FR1+1,x
        sta tab+1,x
        dex
        bpl m0
        lda t
        bpl g3
g2      txa                     ; FR1 multiplies, multiples of FR0
        pha
        ldx #4
m1      lda FR1+1,x
        sta mb,x
        lda FR0+1,x
        sta tab+1,x
        dex
        bpl m1
        pla
g3      sta nb                  ; (last multiplier byte in use)
        lda #0                  ; the largest digit in the multiplier
        sta big
        ldx nb
d0      lda mb,x
        and #$0F
        cmp big
        bcc d1
        sta big
d1      lda mb,x
        lsr @
        lsr @
        lsr @
        lsr @
        cmp big
        bcc d2
        sta big
d2      dex
        bpl d0
        lda #0
        sta tab
        sta hiuse
        ldx #19
pz      sta pb,x
        dex
        bpl pz
        lda big                 ; T[2..big]
        tay
        ldx tfirst,y
        stx tend
        sed
        jsr mkt
        ldy #0                  ; each multiplier byte j
jl      lda mb,y
        beq jn
        sta dg
        sty j
        and #$0F
        beq hi
        tax
        lda tlast,x
        tax
        lda j5,y
        tay
        jsr addp
hi      lda dg
        lsr @
        lsr @
        lsr @
        lsr @
        beq jn1
        sta hiuse
        tax
        lda tlast,x
        tax
        ldy j
        lda j15,y
        tay
        jsr addp
jn1     ldy j
jn      iny
        cpy nb
        bcc jl
        beq jl
        lda hiuse               ; P = PH * 10 + PL
        beq pd
        ldy #4
sh      asl pb+19
        rol pb+18
        rol pb+17
        rol pb+16
        rol pb+15
        rol pb+14
        rol pb+13
        rol pb+12
        rol pb+11
        rol pb+10
        dey
        bne sh
        ldx #9
        clc
ad      lda pb,x
        adc pb+10,x
        sta pb,x
        dex
        bpl ad
pd      cld
        lda pb                  ; 10 bytes: the top five (from the first non-zero)
        beq p1
        inc ex
        ldx #0
        beq p2
p1      ldx #1
p2      ldy #0
p3      lda pb,x
        sta FR0+1,y
        inx
        iny
        cpy #5
        bne p3
        jmp fin
t       dta 0
nb      dta 0
big     dta 0
hiuse   dta 0
.endp

; fp_div: FR0 = FR0 / FR1
.proc fp_div
        lda FR1+1
        bne d1
        sec                     ; divide by zero
        rts
d1      lda FR0+1
        jeq zero
        lda FR0
        eor FR1
        and #$80
        sta sgn
        lda FR1                 ; exponent: EA - EB + $40 (-1 below)
        and #$7F
        sta ex
        lda FR0
        and #$7F
        clc
        adc #$40
        sec
        sbc ex
        jcc zero
        sta ex
        jsr mktab               ; multiples of FR1
        lda #0                  ; R = 00 A0..A4
        sta rem
        ldx #4
r0      lda FR0+1,x
        sta rem+1,x
        dex
        bpl r0
        lda #0
        sta q
        sed
ql      ldy #9                  ; the tens digit: the largest H[h] <= R
h1      ldx hfirst,y
        jsr cmpr
        bcs h2
        dey
        bne h1
        beq h3
h2      sty dg
        ldx hlast,y
        jsr subr
        lda dg
        asl @
        asl @
        asl @
        asl @
        sta dg
        jmp l0
h3      sty dg                  ; (0)
l0      ldy #9                  ; the units digit: the largest T[l] <= R
l1      ldx tfirst,y
        jsr cmpr
        bcs l2
        dey
        bne l1
        beq l3
l2      sty t
        ldx tlast,y
        jsr subr
        lda dg
        ora t
        sta dg
l3      ldx q
        lda dg
        sta quo,x
        ldx #0                  ; R = R * 100
rs      lda rem+1,x
        sta rem,x
        inx
        cpx #5
        bne rs
        lda #0
        sta rem+5
        inc q
        lda q
        cmp #6
        bne ql
        cld
        lda quo                 ; six bytes: five from the first non-zero
        bne q1
        lda ex
        beq zero
        dec ex
        ldx #1
        bne q2
q1      ldx #0
q2      ldy #0
q3      lda quo,x
        sta FR0+1,y
        inx
        iny
        cpy #5
        bne q3
        jmp fin
t       dta 0
.endp

; fin: sign and exponent into FR0. C set = overflow
.proc fin
        lda ex
        cmp #$71
        bcs x
        cmp #$0F                ; below 1E-98: 0 (as SynCalc shows 1E-50*1E-50)
        jcc zero
        ora sgn
        sta FR0
        clc
x       rts
.endp

; zero: FR0 = 0
.proc zero
        cld
        lda #0
        ldx #5
z       sta FR0,x
        dex
        bpl z
        clc
        rts
.endp

; mktab: T[1..9] and H[1..9] from FR1's mantissa (for fp_div)
.proc mktab
        lda #0
        sta tab
        ldx #4
c       lda FR1+1,x
        sta tab+1,x
        sta tab+55,x
        dex
        bpl c
        lda #0
        sta tab+54
        ldy #4                  ; H[1] = T[1] * 10
s       asl tab+59
        rol tab+58
        rol tab+57
        rol tab+56
        rol tab+55
        rol tab+54
        dey
        bne s
        lda #48
        sta tend
        sed
        jsr mkt
        ldx #54                 ; H[i+1] = H[i] + H[1]
h       clc
        lda tab+5,x
        adc tab+59
        sta tab+11,x
        lda tab+4,x
        adc tab+58
        sta tab+10,x
        lda tab+3,x
        adc tab+57
        sta tab+9,x
        lda tab+2,x
        adc tab+56
        sta tab+8,x
        lda tab+1,x
        adc tab+55
        sta tab+7,x
        lda tab+0,x
        adc tab+54
        sta tab+6,x
        inx
        inx
        inx
        inx
        inx
        inx
        cpx #102
        bne h
        cld
        rts
.endp

; mkt: (decimal mode) T[i+1] = T[i] + T[1], up to the entry at tab+tend
.proc mkt
        ldx #0
        beq e
b       clc
        lda tab+5,x
        adc tab+5
        sta tab+11,x
        lda tab+4,x
        adc tab+4
        sta tab+10,x
        lda tab+3,x
        adc tab+3
        sta tab+9,x
        lda tab+2,x
        adc tab+2
        sta tab+8,x
        lda tab+1,x
        adc tab+1
        sta tab+7,x
        lda tab+0,x
        adc tab+0
        sta tab+6,x
        inx
        inx
        inx
        inx
        inx
        inx
e       cpx tend
        bne b
        rts
.endp
tend    dta 0

; addp: (decimal mode) pb[Y-5..Y] += the entry whose last byte is tab+X,
; carrying on up (never past the start of PL or PH: the sums fit)
.proc addp
        lda #5
        sta n
        clc
l       lda pb,y
        adc tab,x
        sta pb,y
        dex
        dey
        dec n
        bpl l
c       bcc x
        lda pb,y
        adc #0
        sta pb,y
        dey
        jmp c
x       rts
n       dta 0
.endp

; cmpr: C set if R >= the entry starting at tab+X (keeps Y)
.proc cmpr
        sty sy
        ldy #0
l       lda rem,y
        cmp tab,x
        bne x
        inx
        iny
        cpy #6
        bne l
x       ldy sy
        rts
sy      dta 0
.endp

; subr: (decimal mode) R -= the entry whose last byte is tab+X
.proc subr
        ldy #5
        sec
l       lda rem,y
        sbc tab,x
        sta rem,y
        dex
        dey
        bpl l
        rts
.endp

; first and last bytes of T[i] and H[i] in tab (index 0 unused)
tfirst  dta 0, 0, 6, 12, 18, 24, 30, 36, 42, 48
tlast   dta 0, 5, 11, 17, 23, 29, 35, 41, 47, 53
hfirst  dta 0, 54, 60, 66, 72, 78, 84, 90, 96, 102
hlast   dta 0, 59, 65, 71, 77, 83, 89, 95, 101, 107
j5      dta 5, 6, 7, 8, 9
j15     dta 15, 16, 17, 18, 19

sgn     dta 0
ex      dta 0
dg      dta 0
j       dta 0
q       dta 0
tab     = fpw_tab           ; (work areas in the main program: fpw_*)
pb      = fpw_pb
mb      = fpw_mb
rem     = fpw_rem
quo     = fpw_quo
fpx_end
        .if fpx_end > $A000
        .error 'fp.asm runs past $A000'
        .endif
        .endl
fp_mul = fpk.fp_mul
fp_div = fpk.fp_div
