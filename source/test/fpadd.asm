; ===========================================================================
; FPADD - checks VBXE Sheet's add and subtract (src/fpadd.asm) against the
; OS math pack on this machine. Needs no VBXE.
;
; 1. Six sums whose results show how the OS rounds (printed in hex).
; 2. 2,000 random adds and 2,000 subtracts (exponents close together) through
;    both; differences counted, the first three shown.
; 3. The first 500 of each, with the OS's results, are written to
;    D:FPADD.DAT (20 bytes each: A, B, the OS's result, C, 0=add 1=sub), for
;    working out the rule if they differ.
; 4. 500 of each timed in frames.
;
; Build: mads test/fpadd.asm -o:build/fpadd.xex
; ===========================================================================

OS_FADD = $DA66
OS_FSUB = $DA60
ICAX1   = $34A
ICAX2   = $34B
FR0     = $D4
FR1     = $E0
RTCLOK  = $12
CH      = $2FC
CIOV    = $E456
ICCOM   = $342
ICBAL   = $344
ICBAH   = $345
ICBLL   = $348
ICBLH   = $349
FPX     = $5000                 ; (VBXE Sheet keeps it at $9C40)
NTEST   = 2000
NTIME   = 500

        org $3000

.proc main
        jsr print
        dta $7D,c'FPADD - VBXE Sheet add/subtract',$9B
        dta c'against this machine''s OS math pack',$9B,$9B,0
        jsr probes
        jsr fopen
        lda #<OS_FADD
        ldx #>OS_FADD
        ldy #0
        jsr check
        lda #<OS_FSUB
        ldx #>OS_FSUB
        ldy #1
        jsr check
        jsr fclose
        jsr print
        dta $9B,c'Timing 500 of each (frames):',$9B,0
        jsr print
        dta c'Add       OS ',0
        lda #<OS_FADD
        ldx #>OS_FADD
        jsr timeit
        jsr print
        dta c'  new ',0
        lda #<fp_add
        ldx #>fp_add
        jsr timeit
        jsr print
        dta $9B,c'Subtract  OS ',0
        lda #<OS_FSUB
        ldx #>OS_FSUB
        jsr timeit
        jsr print
        dta c'  new ',0
        lda #<fp_sub
        ldx #>fp_sub
        jsr timeit
        jsr print
        dta $9B,$9B,c'Press a key for DOS.',$9B,0
        lda #$FF
        sta CH
w       lda CH
        cmp #$FF
        beq w
        lda #$FF
        sta CH
        rts
.endp

; probes: a few sums through the OS, results in hex
.proc probes
        ldx #0
l       stx pi
        ldy #0
c       lda ptab,x
        sta fa,y
        inx
        iny
        cpy #12
        bne c
        lda ptab,x
        sta pop
        jsr setab
        lda pop
        bne s
        jsr OS_FADD
        jmp d
s       jsr OS_FSUB
d       php
        pla
        and #1
        sta cos
        ldx #5
r       lda FR0,x
        sta ros,x
        dex
        bpl r
        ldx #<fa
        jsr phex6
        lda #'+'
        ldy pop
        beq o
        lda #'-'
o       jsr putc
        ldx #<fb
        jsr phex6
        jsr print
        dta $9B,c' = ',0
        ldx #<ros
        jsr phex6
        lda cos
        jsr pdig
        lda #$9B
        jsr putc
        lda pi
        clc
        adc #13
        tax
        cpx #13*6
        bne l
        lda #$9B
        jmp putc
pi      dta 0
pop     dta 0
.endp
ptab    dta $43,$01,$23,$45,$67,$89, $3E,$50,$00,$00,$00,$00, 0  ; 1234567.89+.005
        dta $40,$01,$00,$00,$00,$00, $3B,$01,$00,$00,$00,$00, 1  ; 1-1E-10
        dta $40,$01,$00,$00,$00,$00, $3A,$30,$00,$00,$00,$00, 1  ; 1-3E-11
        dta $40,$01,$00,$00,$00,$00, $3A,$50,$00,$00,$00,$00, 0  ; 1+5E-11
        dta $40,$02,$10,$00,$00,$00, $40,$02,$00,$00,$00,$00, 1  ; 2.1-2
        dta $3F,$33,$33,$33,$33,$33, $3F,$66,$66,$66,$66,$67, 0  ; .333..+.666..7

; fopen / fclose / fput: D:FPADD.DAT on channel 1
.proc fopen
        ldx #$10
        lda #12
        sta ICCOM,x
        jsr CIOV
        ldx #$10
        lda #3
        sta ICCOM,x
        lda #<fname
        sta ICBAL,x
        lda #>fname
        sta ICBAH,x
        lda #8
        sta ICAX1,x
        lda #0
        sta ICAX2,x
        jsr CIOV
        sty fok
        rts
.endp
.proc fclose
        ldx #$10
        lda #12
        sta ICCOM,x
        jmp CIOV
.endp
.proc fput                      ; the case in fa, fb, ros, cos, cop
        lda fok
        bmi x
        ldx #$10
        lda #11
        sta ICCOM,x
        lda #<fa
        sta ICBAL,x
        lda #>fa
        sta ICBAH,x
        lda #20
        sta ICBLL,x
        lda #0
        sta ICBLH,x
        jsr CIOV
x       rts
.endp
fname   dta c'D:FPADD.DAT',$9B
fok     dta 0

; check: the OS routine at (A lo, X hi) against ours (Y: 0 mul, 1 div)
.proc check
        sta osj+1
        stx osj+2
        lda ours_lo,y
        sta nwj+1
        lda ours_hi,y
        sta nwj+2
        sty opi
        lda opname_lo,y
        sta pname+1
        lda opname_hi,y
        sta pname+2
        lda #<1234              ; the same numbers every time
        sta seed
        lda #>1234
        sta seed+1
        lda #0
        sta bad
        sta bad+1
        sta n
        sta n+1
lp      jsr gen                 ; A, B (B's exponent near A's)
        jsr near
        jsr setab
osj     jsr $FFFF
        php
        pla
        and #1
        sta cos
        ldx #5
c1      lda FR0,x
        sta ros,x
        dex
        bpl c1
        lda n+1                 ; the first 500 to the file
        cmp #>500
        bcc fw
        bne nf
        lda n
        cmp #<500
        bcs nf
fw      lda opi
        sta cop
        jsr fput
nf
        jsr setab
nwj     jsr $FFFF
        cld
        php
        pla
        and #1
        sta cnw
        cmp cos
        bne diff
        lda cos                 ; (after an error the result is not used)
        bne ok
        ldx #5
c2      lda FR0,x
        cmp ros,x
        bne diff
        dex
        bpl c2
        bmi ok
diff    lda bad+1
        bne d1
        lda bad
        cmp #3
        bcs d1
        jsr show
d1      inc bad
        bne ok
        inc bad+1
ok      inc n
        bne o1
        inc n+1
o1      lda n
        cmp #<NTEST
        jne lp
        lda n+1
        cmp #>NTEST
        jne lp
pname   jsr $FFFF
        lda bad
        ldx bad+1
        jsr pdec
        jsr print
        dta c' differ',$9B,0
        rts
.endp
ours_lo dta <fp_add, <fp_sub
ours_hi dta >fp_add, >fp_sub
opname_lo dta <padd, <psub
opname_hi dta >padd, >psub
padd    jsr print
        dta c'Add:      2000 tested, ',0
        rts
psub    jsr print
        dta c'Subtract: 2000 tested, ',0
        rts
opi     dta 0

; near: B's exponent A's -6..+6 (and 1 in 8: B's figures = A's)
.proc near
        jsr rnd
        and #15
        cmp #13
        bcs near
        sec
        sbc #6
        clc
        sta t
        lda fa
        and #$7F
        clc
        adc t
        sta t
        lda fb
        and #$80
        ora t
        sta fb
        jsr rnd
        and #7
        bne x
        ldx #4
c       lda fa+1,x
        sta fb+1,x
        dex
        bpl c
x       rts
t       dta 0
.endp

; show: one difference: A, B, the OS's result, ours
.proc show
        ldx #5
s       lda FR0,x
        sta rnw,x
        dex
        bpl s
        jsr print
        dta c' A ',0
        ldx #<fa
        jsr phex6
        jsr print
        dta c' B ',0
        ldx #<fb
        jsr phex6
        jsr print
        dta $9B,c' OS ',0
        ldx #<ros
        jsr phex6
        lda cos
        jsr pdig
        jsr print
        dta c' new ',0
        ldx #<rnw
        jsr phex6
        lda cnw
        jsr pdig
        jsr print
        dta $9B,0
        rts
.endp

; timeit: NTIME calls of the routine at (A lo, X hi); prints the frames
.proc timeit
        sta j+1
        stx j+2
        lda #<4321
        sta seed
        lda #>4321
        sta seed+1
        ldx #0                  ; numbers made first, so only the call is timed
g       stx i
        jsr gen
        jsr near
        ldx i
        ldy #0
g1      lda fa,y
        sta pool,x
        inx
        iny
        cpy #12
        bne g1
        cpx #252                ; (21 pairs)
        bcc g
        lda #<NTIME
        sta n
        lda #>NTIME
        sta n+1
        lda RTCLOK+2
w       cmp RTCLOK+2
        beq w
        lda RTCLOK+2
        sta t0
        lda RTCLOK+1
        sta t0+1
        ldx #0
l       stx i
        ldy #0
l1      lda pool,x
        sta FR0,y
        lda pool+6,x
        sta FR1,y
        inx
        iny
        cpy #6
        bne l1
j       jsr $FFFF
        cld
        lda i
        clc
        adc #12
        cmp #252
        bcc l2
        lda #0
l2      tax
        lda n
        bne l3
        dec n+1
l3      dec n
        lda n
        ora n+1
        bne l
        sec
        lda RTCLOK+2
        sbc t0
        pha
        lda RTCLOK+1
        sbc t0+1
        tax
        pla
        jmp pdec
i       dta 0
t0      dta 0, 0
.endp

; gen: a random pair into fa, fb
.proc gen
        ldx #0
        jsr one
        ldx #6
        jmp one
.endp

; one: a random number at fa+X (X = 0 or 6): exponent $3C-$43, sign, first
; byte 1..99, then four bytes of which the last 0-3 may be zero
.proc one
        stx o
        jsr rnd
        and #7
        clc
        adc #$3C
        sta t
        jsr rnd
        and #$80
        ora t
        ldx o
        sta fa,x
f       jsr bcd2
        beq f
        ldx o
        sta fa+1,x
        jsr rnd
        and #3
        sta k                   ; the last k bytes (0-3) left zero
        lda #6
        sec
        sbc k
        sta k                   ; bytes 2..k-1 random
        ldy #2
b       lda #0
        cpy k
        bcs z
        jsr bcd2
z       ldx o
        stx t
        pha
        tya
        clc
        adc t
        tax
        pla
        sta fa,x
        iny
        cpy #6
        bne b
        rts
o       dta 0
t       dta 0
k       dta 0
.endp

; bcd2: a random BCD byte 00..99 (Z from it)
.proc bcd2
        jsr digit
        asl @
        asl @
        asl @
        asl @
        sta t
        jsr digit
        ora t
        rts
t       dta 0
.endp

; digit: random 0..9
.proc digit
        jsr rnd
        and #15
        cmp #10
        bcs digit
        rts
.endp

; rnd: 16-bit xorshift -> A
.proc rnd
        lda seed+1
        lsr @
        lda seed
        ror @
        eor seed+1
        sta seed+1
        ror @
        eor seed
        sta seed
        eor seed+1
        sta seed+1
        rts
.endp

; setab: FR0 = fa, FR1 = fb
.proc setab
        ldx #5
c       lda fa,x
        sta FR0,x
        lda fb,x
        sta FR1,x
        dex
        bpl c
        rts
.endp

; print: the text after the JSR (ends with 0) to E:
.proc print
        pla
        sta p+1
        pla
        sta p+2
l       inc p+1
        bne p
        inc p+2
p       lda $FFFF
        beq x
        jsr putc
        jmp l
x       lda p+2
        pha
        lda p+1
        pha
        rts
.endp

; putc: A to E:
.proc putc
        sta b
        txa
        pha
        tya
        pha
        ldx #0
        lda #11                 ; PUT CHARS
        sta ICCOM,x
        lda #<b
        sta ICBAL,x
        lda #>b
        sta ICBAH,x
        lda #1
        sta ICBLL,x
        lda #0
        sta ICBLH,x
        jsr CIOV
        pla
        tay
        pla
        tax
        rts
b       dta 0
.endp

; pdec: A lo, X hi in decimal
.proc pdec
        sta v
        stx v+1
        lda #0
        sta lead
        ldy #0
d       ldx #0
s       lda v
        sec
        sbc plo,y
        pha
        lda v+1
        sbc phi,y
        bcc e
        sta v+1
        pla
        sta v
        inx
        bne s
e       pla
        txa
        bne o
        lda lead
        bne o
        cpy #4
        bne n
o       sta lead
        txa
        ora #'0'
        jsr putc
        lda #1
        sta lead
n       iny
        cpy #5
        bne d
        rts
v       dta 0, 0
lead    dta 0
plo     dta <10000, <1000, <100, <10, <1
phi     dta >10000, >1000, >100, >10, >1
.endp

; phex6: six bytes at page-0-relative fa/fb/ros/rnw (X = low byte) in hex
.proc phex6
        stx a+1
        ldy #0
l       sty i
a       lda fa,y
        jsr phex
        ldy i
        iny
        cpy #6
        bne l
        rts
i       dta 0
.endp

.proc phex
        pha
        lsr @
        lsr @
        lsr @
        lsr @
        jsr pdig
        pla
        and #15
.endp
.proc pdig
        cmp #10
        bcc d
        adc #6
d       adc #'0'
        jmp putc
.endp

seed    dta 0, 0
bad     dta 0, 0
n       dta 0, 0
cnw     dta 0
        .align $100
fa      .ds 6                   ; (fa, fb, ros, cos, cop: one record of the file)
fb      .ds 6
ros     .ds 6
cos     .ds 1
cop     .ds 1
rnw     .ds 6
pool    .ds 256

fpa_w   .ds 6
fpa_e   .ds 1

        icl '../src/fpadd.asm'

        run main
