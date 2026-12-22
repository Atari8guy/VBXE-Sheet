; ===========================================================================
; FPTEST - checks VBXE Sheet's multiply and divide (src/fp.asm) against the
; OS math pack on this machine, and times both. Needs no VBXE.
;
; 2,000 random multiplies and 2,000 divides go through both; any result that
; differs (all six bytes and the error flag are compared) is counted and the
; first three are shown. Then 500 of each are timed in frames.
;
; Build: mads test/fptest.asm -o:build/fptest.xex
; ===========================================================================

OS_FMUL = $DADB
OS_FDIV = $DB28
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
        dta $7D,c'FPTEST - VBXE Sheet multiply/divide',$9B
        dta c'against this machine''s OS math pack',$9B,$9B,0
        lda #<OS_FMUL
        ldx #>OS_FMUL
        ldy #0
        jsr check
        lda #<OS_FDIV
        ldx #>OS_FDIV
        ldy #1
        jsr check
        jsr print
        dta $9B,c'Timing 500 of each (frames):',$9B,0
        jsr print
        dta c'Multiply  OS ',0
        lda #<OS_FMUL
        ldx #>OS_FMUL
        jsr timeit
        jsr print
        dta c'  new ',0
        lda #<fp_mul
        ldx #>fp_mul
        jsr timeit
        jsr print
        dta $9B,c'Divide    OS ',0
        lda #<OS_FDIV
        ldx #>OS_FDIV
        jsr timeit
        jsr print
        dta c'  new ',0
        lda #<fp_div
        ldx #>fp_div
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

; check: the OS routine at (A lo, X hi) against ours (Y: 0 mul, 1 div)
.proc check
        sta osj+1
        stx osj+2
        lda ours_lo,y
        sta nwj+1
        lda ours_hi,y
        sta nwj+2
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
lp      jsr gen                 ; A, B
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
        bne lp
        lda n+1
        cmp #>NTEST
        bne lp
pname   jsr $FFFF
        lda bad
        ldx bad+1
        jsr pdec
        jsr print
        dta c' differ',$9B,0
        rts
.endp
ours_lo dta <fp_mul, <fp_div
ours_hi dta >fp_mul, >fp_div
opname_lo dta <pmul, <pdiv
opname_hi dta >pmul, >pdiv
pmul    jsr print
        dta c'Multiply: 2000 tested, ',0
        rts
pdiv    jsr print
        dta c'Divide:   2000 tested, ',0
        rts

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
cos     dta 0
cnw     dta 0
        .align $100
fa      .ds 6
fb      .ds 6
ros     .ds 6
rnw     .ds 6
pool    .ds 256

fpw_tab .ds 108
fpw_pb  .ds 20
fpw_mb  .ds 5
fpw_rem .ds 6
fpw_quo .ds 6

        icl '../src/fp.asm'

        run main
