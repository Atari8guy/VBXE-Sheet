; ---------------------------------------------------------------------------
; fn.asm - @functions, ranges and @IF (milestone 5 step 2)
;
; Called from ev_prim with the token at tp in A. Results go in FR0.
; Calculation errors go through ev_soft (E, or 0 in an @IF branch not taken);
; malformed formulas through ev_syntax.
; ---------------------------------------------------------------------------

TK_SUM  = $26                   ; first function that takes ranges
TK_FV   = $2D
TK_VAR  = $2E
TK_SD   = $2F
TK_NPV  = $30
TK_PMT  = $31
TK_LOOK = $32
TK_MIN  = $27
TK_MAX  = $28
TK_AVG  = $29
TK_MEAN = $2A
TK_CNT  = $2B
TK_RNG  = $2C

.proc ev_func
        cmp #TK_IF
        bne n1
        jmp fn_if
n1      cmp #TK_PI
        bne n2
        inc tp
        ldx #<c_pi
        ldy #>c_pi
        jmp FLD0R
n2      cmp #TK_FN0
        bcc syn
        cmp #TK_PI
        bcs syn
        pha                     ; the function, kept on the 6502 stack
        inc tp
        lda #TK_LP
        jsr need
        pla
        cmp #TK_SUM
        bcs multi
        pha                     ; one argument: ABS .. ATAN
        jsr ev_add
        lda #TK_RP
        jsr need
        pla
        sec
        sbc #TK_FN0
        jsr m_call
        bcc ok
        jmp ev_soft
ok      rts
multi   cmp #TK_FV
        beq fv
        cmp #TK_PMT
        beq pmt
        cmp #TK_NPV
        bne m1
        jmp f_npv
m1      cmp #TK_LOOK
        bne m2
        jmp f_look
m2      jmp f_stat              ; SUM MIN MAX AVG MEAN CNT RNG VAR SD
fv      lda #0
        beq three
pmt     lda #1
three   pha
        jsr args3
        pla
        beq f
        jmp f_pmt
f       jmp f_fv
syn     jmp ev_syntax
.endp

; need: the token at tp must be A; step past it
.proc need
        ldx tp
        cmp tbuf,x
        bne e
        inc tp
        rts
e       jmp ev_syntax
.endp

; m_call: one-argument function number A (0 = ABS) on FR0 -> FR0, C = error
.proc m_call
        asl @
        tax
        lda m_vec+1,x
        pha
        lda m_vec,x
        pha
        rts
.endp
m_vec   dta a(m_abs-1), a(m_int-1), a(LOG10-1), a(LOG-1), a(EXP-1), a(m_sqrt-1)
        dta a(m_sin-1), a(m_cos-1), a(m_tan-1), a(m_asin-1), a(m_acos-1), a(m_atan-1)

; ===========================================================================
; one-argument maths. FR0 -> FR0, C set = error. Leaf routines: no evaluation
; inside, so they share the work areas below.

.proc m_abs
        lda FR0
        and #$7F
        sta FR0
        clc
        rts
.endp

; m_int: the whole-number part (towards zero), by clearing the fraction digits
.proc m_int
        lda FR0
        and #$7F
        beq x                   ; zero
        sec
        sbc #$40                ; e: value = m1 x 100^e + ...
        bmi zero                ; below 1
        cmp #4
        bcs x                   ; no fraction digits
        tax                     ; keep bytes 1..e+1, clear the rest
        inx
        inx
        lda #0
c       sta FR0,x
        inx
        cpx #6
        bne c
x       clc
        rts
zero    jsr ZFR0
        clc
        rts
.endp

; m_sqrt: Newton's method, y = (y + a / y) / 2, four times from a first guess
; of about two digits: a = m x 100^e (m = 1..99.99) -> sqrt(m) x 10^e
.proc m_sqrt
        lda FR0
        jeq x                   ; sqrt 0 = 0
        jmi e
        ldx #<sq_a
        ldy #>sq_a
        jsr FST0R
        lda FR0+1               ; m's first digit pair, BCD -> binary
        lsr @
        lsr @
        lsr @
        lsr @
        tax                     ; tens digit
        lda FR0+1
        and #$0F
        cpx #0
        bne big
        tay                     ; 1..9: entries 0..8
        dey
        jmp got
big     txa                     ; 10..99: entries 9..17 by tens digit
        clc
        adc #8
        tay
got     lda sq_tab,y
        sta g
        lda FR0                 ; e, then the exponent of the guess: e / 2 (floor)
        sec
        sbc #$40
        sta ee
        cmp #$80
        ror @
        clc
        adc #$40
        sta FR0
        lda #0
        sta FR0+3
        sta FR0+4
        sta FR0+5
        lda ee                  ; e odd: guess x 10 = the two digits as one pair
        and #1
        beq even
        lda g
        sta FR0+1
        lda #0
        sta FR0+2
        jmp lp0
even    lda g                   ; e even: d.d = pairs 0d d0
        lsr @
        lsr @
        lsr @
        lsr @
        sta FR0+1
        lda g
        asl @
        asl @
        asl @
        asl @
        sta FR0+2
lp0     lda #4
        sta n
lp      ldx #<sq_y
        ldy #>sq_y
        jsr FST0R
        ldx #<sq_a
        ldy #>sq_a
        jsr FLD0R
        ldx #<sq_y
        ldy #>sq_y
        jsr FLD1R
        jsr FDIV
        bcs e
        ldx #<sq_y              ; y + (a/y - y)/2: (y + a/y)/2 can pass 1,
        ldy #>sq_y              ; where a number keeps only nine figures
        jsr FLD1R
        jsr FSUB
        ldx #<c_half
        ldy #>c_half
        jsr FLD1R
        jsr FMUL
        ldx #<sq_y
        ldy #>sq_y
        jsr FLD1R
        jsr FADD
        dec n
        bne lp
x       clc
        rts
e       sec
        rts
n       dta 0
g       dta 0
ee      dta 0
.endp

; sine and cosine: x = N * pi/2 + r with |r| <= pi/4, then by quadrant
; (N + 0 for sine, N + 1 for cosine) sin r, cos r, -sin r, -cos r
.proc m_sin
        lda FR0
        and #$80
        sta tg_sign             ; sin(-x) = -sin x
        lda #0
        jmp trig
.endp
.proc m_cos
        lda #0
        sta tg_sign             ; cos(-x) = cos x
        lda #1
        jmp trig
.endp
.proc trig
        sta tg_q
        lda FR0
        and #$7F
        sta FR0
        ldx #<tg_x
        ldy #>tg_x
        jsr FST0R
        ldx #<c_2pi             ; N = round(x * 2/pi)
        ldy #>c_2pi
        jsr FLD1R
        jsr FMUL
        jsr FPI
        bcs e                   ; too large to reduce
        lda FR0
        clc
        adc tg_q
        and #3
        sta tg_q
        jsr IFP                 ; r = (x - N * p1) - N * p2, p1 + p2 = pi/2
        ldx #<tg_n              ; (p1 has few digits, so N * p1 is exact)
        ldy #>tg_n
        jsr FST0R
        ldx #<c_p1
        ldy #>c_p1
        jsr FLD1R
        jsr FMUL
        jsr FMOVE
        ldx #<tg_x
        ldy #>tg_x
        jsr FLD0R
        jsr FSUB
        ldx #<tg_x
        ldy #>tg_x
        jsr FST0R
        ldx #<tg_n
        ldy #>tg_n
        jsr FLD0R
        ldx #<c_p2
        ldy #>c_p2
        jsr FLD1R
        jsr FMUL
        jsr FMOVE
        ldx #<tg_x
        ldy #>tg_x
        jsr FLD0R
        jsr FSUB
        lda tg_q
        and #1
        bne cs
        jsr sin_r
        jmp sg
cs      jsr cos_r
sg      lda tg_q                ; quadrants 2 and 3 negate
        and #2
        beq s2
        lda tg_sign
        eor #$80
        sta tg_sign
s2      lda FR0
        beq x
        eor tg_sign
        sta FR0
x       clc
        rts
e       sec
        rts
.endp

; sin_r / cos_r: |r| <= pi/4 in FR0 -> sin r / cos r (Taylor series), as
; sin r = r - r z Q(z) and cos r = .5 + (.5 - z Q(z)), z = r^2: never
; "1 minus a little", which loses two figures with the OS's add
.proc sin_r
        ldx #<tg_r
        ldy #>tg_r
        jsr FST0R
        jsr FMOVE
        jsr FMUL                ; z = r^2
        ldx #<p_sin
        ldy #>p_sin
        lda #P_SIN_N
        jsr poly
        jsr zmul                ; z Q
        ldx #<tg_r
        ldy #>tg_r
        jmp xsub                ; r - r z Q
.endp
.proc cos_r
        jsr FMOVE
        jsr FMUL
        ldx #<p_cos
        ldy #>p_cos
        lda #P_COS_N
        jsr poly
        jsr zmul                ; z Q
        jsr FMOVE
        ldx #<c_half
        ldy #>c_half
        jsr FLD0R
        jsr FSUB                ; .5 - z Q
        ldx #<c_half
        ldy #>c_half
        jsr FLD1R
        jmp FADD
.endp

; zmul: FR0 = FR0 * z (the z poly was given)
.proc zmul
        ldx #<pl_z
        ldy #>pl_z
        jsr FLD1R
        jmp FMUL
.endp

; xsub: FR0 = x - x * FR0, x at X/Y
.proc xsub
        stx a+1
        sty b+1
        jsr FLD1R
        jsr FMUL
        jsr FMOVE
a       ldx #0
b       ldy #0
        jsr FLD0R
        jmp FSUB
.endp

; poly: FR0 = z; coefficients at X/Y (A of them, highest power first)
; -> FR0 = c0 z^(A-1) + ... + c(A-1), by Horner's rule from 0
.proc poly
        stx p+1
        sty p+2
        sta n
        ldx #<pl_z
        ldy #>pl_z
        jsr FST0R
        lda #0
        sta off
        jsr ZFR0
lp      ldx #<pl_z              ; acc = acc * z + c
        ldy #>pl_z
        jsr FLD1R
        jsr FMUL
        ldy off
        ldx #0
p       lda $FFFF,y
        sta FR1,x
        iny
        inx
        cpx #6
        bne p
        sty off
        jsr FADD
        dec n
        bne lp
        rts
n       dta 0
off     dta 0
.endp

; m_tan: sin / cos
.proc m_tan
        ldx #<tn_x
        ldy #>tn_x
        jsr FST0R
        jsr m_cos
        bcs e
        lda FR0
        beq e                   ; cos x = 0
        ldx #<tn_c
        ldy #>tn_c
        jsr FST0R
        ldx #<tn_x
        ldy #>tn_x
        jsr FLD0R
        jsr m_sin
        bcs e
        ldx #<tn_c
        ldy #>tn_c
        jsr FLD1R
        jmp FDIV
e       sec
        rts
.endp

; m_atan: |x| > 1 uses pi/2 - atan(1/x); above tan 15 degrees,
; atan x = pi/6 + atan((x sqrt3 - 1) / (x + sqrt3)); then the series
.proc m_atan
        lda FR0
        and #$80
        sta at_sign
        lda FR0
        and #$7F
        sta FR0
        jeq x
        lda #0
        sta at_inv
        sta at_off
        ldx #<at_x
        ldy #>at_x
        jsr FST0R
        ldx #<c_one             ; x > 1 ?
        ldy #>c_one
        jsr FLD1R
        jsr FSUB
        lda FR0
        bmi le1
        beq le1
        inc at_inv              ; x = 1 / x
        ldx #<c_one
        ldy #>c_one
        jsr FLD0R
        ldx #<at_x
        ldy #>at_x
        jsr FLD1R
        jsr FDIV
        ldx #<at_x
        ldy #>at_x
        jsr FST0R
le1     ldx #<at_x              ; x > tan 15 degrees ?
        ldy #>at_x
        jsr FLD0R
        ldx #<c_tan15
        ldy #>c_tan15
        jsr FLD1R
        jsr FSUB
        lda FR0
        bmi sm
        beq sm
        inc at_off
        ldx #<at_x              ; (x + sqrt3) -> at_d
        ldy #>at_x
        jsr FLD0R
        ldx #<c_sqrt3
        ldy #>c_sqrt3
        jsr FLD1R
        jsr FADD
        ldx #<at_d
        ldy #>at_d
        jsr FST0R
        ldx #<at_x              ; x sqrt3 - 1
        ldy #>at_x
        jsr FLD0R
        ldx #<c_sqrt3
        ldy #>c_sqrt3
        jsr FLD1R
        jsr FMUL
        ldx #<c_half            ; (- .5 - .5: no figures lost)
        ldy #>c_half
        jsr FLD1R
        jsr FSUB
        ldx #<c_half
        ldy #>c_half
        jsr FLD1R
        jsr FSUB
        ldx #<at_d
        ldy #>at_d
        jsr FLD1R
        jsr FDIV
        ldx #<at_x
        ldy #>at_x
        jsr FST0R
sm      ldx #<at_x              ; series: x - x z Q(z), z = x^2
        ldy #>at_x
        jsr FLD0R
        jsr FMOVE
        jsr FMUL
        ldx #<p_atn
        ldy #>p_atn
        lda #P_ATN_N
        jsr poly
        jsr zmul
        ldx #<at_x
        ldy #>at_x
        jsr xsub
        lda at_off
        beq no
        ldx #<c_pi6
        ldy #>c_pi6
        jsr FLD1R
        jsr FADD
no      lda at_inv
        beq ni
        jsr pi2sub              ; pi/2 - result
ni      lda FR0
        beq x
        ora at_sign
        sta FR0
x       clc
        rts
.endp

; m_asin: atan(x / sqrt(1 - x^2)); x = +-1 gives +-pi/2; |x| > 1 is an error
.proc m_asin
        lda FR0
        and #$80
        sta as_sign
        lda FR0
        and #$7F
        sta FR0
        ldx #<as_x
        ldy #>as_x
        jsr FST0R
        jsr FMOVE               ; 1 - x^2
        jsr FMUL
        jsr halfsub
        lda FR0
        bmi e
        bne mid
        ldx #<c_pi2             ; |x| = 1
        ldy #>c_pi2
        jsr FLD0R
        jmp sg
mid     jsr m_sqrt
        bcs e
        jsr FMOVE
        ldx #<as_x
        ldy #>as_x
        jsr FLD0R
        jsr FDIV
        bcs e
        jsr m_atan
sg      lda FR0
        beq x
        ora as_sign
        sta FR0
x       clc
        rts
e       sec
        rts
.endp

; m_acos: pi/2 - asin x
; m_acos: atan(sqrt(1 - x^2) / |x|), and pi minus that for x < 0 (not
; pi/2 - asin x, which cancels near x = 1); acos 0 = pi/2
.proc m_acos
        lda FR0
        and #$80
        sta as_sign
        lda FR0
        and #$7F
        sta FR0
        beq z
        ldx #<as_x
        ldy #>as_x
        jsr FST0R
        jsr FMOVE
        jsr FMUL
        jsr halfsub             ; 1 - x^2
        lda FR0
        bmi e
        jsr m_sqrt
        bcs e
        ldx #<as_x
        ldy #>as_x
        jsr FLD1R
        jsr FDIV
        bcs e
        jsr m_atan
        bcs e
        lda as_sign
        beq x
        jsr FMOVE               ; pi - it
        ldx #<c_pi
        ldy #>c_pi
        jsr FLD0R
        jmp FSUB
x       clc
        rts
z       ldx #<c_pi2
        ldy #>c_pi2
        jsr FLD0R
        clc
        rts
e       sec
        rts
.endp

; halfsub: FR0 = 1 - FR0, worked out as .5 + (.5 - FR0)
.proc halfsub
        jsr FMOVE
        ldx #<c_half
        ldy #>c_half
        jsr FLD0R
        jsr FSUB
        ldx #<c_half
        ldy #>c_half
        jsr FLD1R
        jmp FADD
.endp

; pi2sub: FR0 = pi/2 - FR0, as (pi/4 - FR0) + pi/4: pi/2 itself, starting
; 01, keeps only nine figures, and pi/2 - .78 would lose two more
.proc pi2sub
        jsr FMOVE
        ldx #<c_pi4
        ldy #>c_pi4
        jsr FLD0R
        jsr FSUB
        ldx #<c_pi4
        ldy #>c_pi4
        jsr FLD1R
        jmp FADD
.endp

; ===========================================================================
; args3: three arguments (a, b, c) -> fa_a, fa_b, fa_c
.proc args3
        jsr ev_add
        jsr push0
        lda #TK_COMMA
        jsr need
        jsr ev_add
        jsr push0
        lda #TK_COMMA
        jsr need
        jsr ev_add
        lda #TK_RP
        jsr need
        ldx #<fa_c
        ldy #>fa_c
        jsr FST0R
        jsr pop0
        ldx #<fa_b
        ldy #>fa_b
        jsr FST0R
        jsr pop0
        ldx #<fa_a
        ldy #>fa_a
        jmp FST0R
.endp

; growth: (1 + fa_b) ^ (A = 0: fa_c, 1: -fa_c) -> FR0, C = error.
; For a rate below 50%, ln(1 + b) = 2 atanh(b / (2 + b)) by series, so the
; digits of b are not lost by adding it to 1 first.
.proc growth
        sta ng
        ldx #<fa_c
        ldy #>fa_c
        jsr FLD0R
        lda ng
        beq p
        lda FR0
        beq p
        eor #$80
        sta FR0
p       ldx #<pw_y
        ldy #>pw_y
        jsr FST0R
        jsr whole               ; a whole-number term, and 1 + b exact (no
        bcs ser                 ; figures of b lost): multiply, as ^ does
        ldx #<fa_b
        ldy #>fa_b
        jsr FLD0R
        ldx #<c_one
        ldy #>c_one
        jsr FLD1R
        jsr FADD
        ldx #<c_one
        ldy #>c_one
        jsr FLD1R
        jsr FSUB
        ldx #5
cb      lda FR0,x
        cmp fa_b,x
        bne ser
        dex
        bpl cb
        jmp large
ser     ldx #<fa_b              ; |b| < 1/2 ?
        ldy #>fa_b
        jsr FLD0R
        lda FR0
        and #$7F
        sta FR0
        ldx #<c_half
        ldy #>c_half
        jsr FLD1R
        jsr FSUB
        lda FR0
        bmi small
large   ldx #<fa_b              ; large: (1 + b) ^ n
        ldy #>fa_b
        jsr FLD0R
        ldx #<c_one
        ldy #>c_one
        jsr FLD1R
        jsr FADD
        jmp fpow
small   ldx #<fa_b              ; u = b / (2 + b)
        ldy #>fa_b
        jsr FLD0R
        ldx #<c_two
        ldy #>c_two
        jsr FLD1R
        jsr FADD
        jsr FMOVE
        ldx #<fa_b
        ldy #>fa_b
        jsr FLD0R
        jsr FDIV
        ldx #<gr_u
        ldy #>gr_u
        jsr FST0R
        jsr FMOVE               ; ln(1 + b) = u * P(u^2)
        jsr FMUL
        ldx #<p_l1p
        ldy #>p_l1p
        lda #P_L1P_N
        jsr poly
        ldx #<gr_u
        ldy #>gr_u
        jsr FLD1R
        jsr FMUL
        ldx #<pw_y              ; e ^ (n ln(1 + b))
        ldy #>pw_y
        jsr FLD1R
        jsr FMUL
        bcs x
        jmp EXP
x       rts
ng      dta 0
.endp

; @FV(payment, interest, term) = payment * ((1 + i)^n - 1) / i
.proc f_fv
        lda #0
        jsr growth
        bcs e
        ldx #<c_one
        ldy #>c_one
        jsr FLD1R
        jsr FSUB
        ldx #<fa_b
        ldy #>fa_b
        jsr FLD1R
        lda FR1
        beq e
        jsr FDIV
        bcs e
        ldx #<fa_a
        ldy #>fa_a
        jsr FLD1R
        jsr FMUL
        bcs e
        rts
e       jmp ev_soft
.endp

; @PMT(principal, interest, term) = principal * i / (1 - (1 + i)^-n)
.proc f_pmt
        lda #1
        jsr growth
        bcs e
        jsr halfsub             ; 1 - (1 + i)^-n
        lda FR0
        beq e
        ldx #<fa_c              ; fa_c is free now: keep the divisor
        ldy #>fa_c
        jsr FST0R
        ldx #<fa_a
        ldy #>fa_a
        jsr FLD0R
        ldx #<fa_b
        ldy #>fa_b
        jsr FLD1R
        jsr FMUL
        bcs e
        ldx #<fa_c
        ldy #>fa_c
        jsr FLD1R
        jsr FDIV
        bcs e
        rts
e       jmp ev_soft
.endp

; ===========================================================================
; ranges

; ref_at: a reference at tp -> rf_c, rf_r, tp moved past it. C set = none.
; rf_bad set if it is off the sheet.
.proc ref_at
        ldx tp
        lda tbuf,x
        cmp #TK_REL
        bne a
        lda ev_c
        clc
        adc tbuf+2,x
        sta rf_c
        lda ev_r
        clc
        adc tbuf+1,x
        sta rf_r
        lda #3
        bne ok
a       cmp #TK_ABS
        bne no
        lda tbuf+3,x
        cmp #TK_ABSE
        bne no
        lda tbuf+2,x
        sta rf_c
        lda tbuf+1,x
        sta rf_r
        lda #4
ok      clc
        adc tp
        sta tp
        lda rf_c
        cmp #SHEET_COLS
        bcs bad
        lda rf_r
        cmp #SHEET_ROWN
        bcs bad
        clc
        rts
bad     lda #1
        sta rf_bad
        clc
        rts
no      sec
        rts
.endp

; arg_range: A1:B5 (or one reference followed by , or ) ) at tp -> rg_c1, rg_r1,
; rg_c2, rg_r2 (corners in order). C set = not a range here, tp unchanged.
.proc arg_range
        lda tp
        sta save
        lda #0
        sta rf_bad
        jsr ref_at
        bcs no
        lda rf_c
        sta rg_c1
        sta rg_c2
        lda rf_r
        sta rg_r1
        sta rg_r2
        ldx tp
        lda tbuf,x
        cmp #TK_COMMA
        beq chk
        cmp #TK_RP
        beq chk
        cmp #TK_COLON
        bne no
        inc tp
        jsr ref_at
        bcs syn
        lda rf_c
        cmp rg_c1
        bcs c2
        ldx rg_c1
        stx rg_c2
        sta rg_c1
        jmp r
c2      sta rg_c2
r       lda rf_r
        cmp rg_r1
        bcs r2
        ldx rg_r1
        stx rg_r2
        sta rg_r1
        jmp chk
r2      sta rg_r2
chk     lda rf_bad              ; off the sheet: error, or A1 in a skipped branch
        beq ok
        jsr ev_soft
        lda #0
        sta rg_c1
        sta rg_c2
        sta rg_r1
        sta rg_r2
ok      clc
        rts
no      lda save
        sta tp
        sec
        rts
syn     jmp ev_syntax
save    dta 0
.endp

; rg_first / rg_next: walk the range row by row (st_c, st_r). rg_next: C set = done
.proc rg_first
        lda rg_c1
        sta st_c
        lda rg_r1
        sta st_r
        rts
.endp
.proc rg_next
        lda st_c
        cmp rg_c2
        bcs nr
        inc st_c
        clc
        rts
nr      lda rg_c1
        sta st_c
        lda st_r
        cmp rg_r2
        bcs x
        inc st_r
        clc
x       rts
.endp

; cell_num: (st_c, st_r) -> FR0, C clear if it holds a number; C set if empty
; or a label. A cell showing E is a number 0 here, as in SynCalc (it is
; counted by @CNT and @AVG there).
.proc cell_num
        jsr idx_ptr
        ldy #0
        lda (PTR),y
        sta cp
        iny
        lda (PTR),y
        sta cp+1
        ora cp
        beq no
        jsr para_ptr
        ldy #0
        lda (PTR),y
        and #$C0
        cmp #$80
        bne no
        ldy #2
        lda (PTR),y
        and #$20
        bne err
        ldy #4
c       lda (PTR),y
        sta FR0-4,y
        iny
        cpy #10
        bne c
        clc
        rts
err     jsr ZFR0
        clc
        rts
no      sec
        rts
.endp

; ===========================================================================
; statistics: SUM MIN MAX AVG MEAN CNT RNG VAR SD. Each argument is a range
; (blank and text cells ignored) or a value. VAR and SD take a second pass.
; Their state (acc block) is saved around argument expressions, which may
; contain statistics of their own.
.proc f_stat
        sta ac_fn
        lda tp
        sta ac_start
        lda #0
        sta ac_pass
        sta ac_n
        sta ac_n+1
        sta ac_have
        jsr ZFR0
        ldx #<ac_sum
        ldy #>ac_sum
        jsr FST0R
        ldx #<ac_sq
        ldy #>ac_sq
        jsr FST0R
pass    lda ac_start
        sta tp
arg     jsr arg_range
        bcs expr
        jsr rg_first
cell    jsr cell_num
        bcs skip
        jsr acc_value
skip    jsr rg_next
        bcc cell
        jmp sep
expr    ldx #<ac_blk
        ldy #>ac_blk
        lda #AC_LEN
        jsr blk_push
        jsr ev_add
        ldx #<ac_blk
        ldy #>ac_blk
        lda #AC_LEN
        jsr blk_pop
        jsr acc_value
sep     ldx tp
        lda tbuf,x
        cmp #TK_COMMA
        bne end
        inc tp
        jmp arg
end     lda #TK_RP
        jsr need
        lda ac_pass
        jne done2
        lda ac_fn               ; after the first pass
        cmp #TK_SUM
        bne n1
        jmp ld_sum
n1      cmp #TK_CNT
        bne n2
        jmp ld_cnt
n2      ldx ac_have             ; MIN, MAX, RNG of no numbers: 0
        bne n2a
        cmp #TK_MIN
        jeq zero
        cmp #TK_MAX
        jeq zero
        cmp #TK_RNG
        jeq zero
n2a     cmp #TK_MIN
        bne n3
        jmp ld_min
n3      cmp #TK_MAX
        bne n4
        jmp ld_max
n4      cmp #TK_RNG
        bne n5
        ldx #<ac_min
        ldy #>ac_min
        jsr FLD1R
        jsr ld_max
        jmp FSUB
n5      cmp #TK_MEAN
        bne avg
        jsr ld_n                ; MEAN: sum / (n - 1)
        ldx #<c_one
        ldy #>c_one
        jsr FLD1R
        jsr FSUB
        jmp div
avg     jsr ld_n                ; AVG, and the mean for VAR and SD
div     jsr FMOVE
        lda FR1
        beq e
        jsr ld_sum
        jsr FDIV
        lda ac_fn
        cmp #TK_VAR
        beq p2
        cmp #TK_SD
        beq p2
        rts
p2      ldx #<ac_mean
        ldy #>ac_mean
        jsr FST0R
        inc ac_pass
        jmp pass
done2   jsr ld_n                ; VAR = sum of squares / (n - 1); SD = sqrt VAR
        ldx #<c_one
        ldy #>c_one
        jsr FLD1R
        jsr FSUB
        jsr FMOVE
        lda FR1
        beq e
        ldx #<ac_sq
        ldy #>ac_sq
        jsr FLD0R
        jsr FDIV
        lda ac_fn
        cmp #TK_SD
        bne x
        jsr m_sqrt
        bcs e
x       rts
zero    jmp ZFR0
e       jmp ev_soft
ld_sum  ldx #<ac_sum
        ldy #>ac_sum
        jmp FLD0R
ld_min  ldx #<ac_min
        ldy #>ac_min
        jmp FLD0R
ld_max  ldx #<ac_max
        ldy #>ac_max
        jmp FLD0R
ld_cnt
ld_n    lda ac_n
        sta FR0
        lda ac_n+1
        sta FR0+1
        jmp IFP
.endp

; acc_value: FR0 into the accumulators
.proc acc_value
        ldx #<ac_v
        ldy #>ac_v
        jsr FST0R
        lda ac_pass
        beq p1
        ldx #<ac_mean           ; second pass: sq += (v - mean)^2
        ldy #>ac_mean
        jsr FLD1R
        jsr FSUB
        jsr FMOVE
        jsr FMUL
        bcs e
        ldx #<ac_sq
        ldy #>ac_sq
        jsr FLD1R
        jsr FADD
        bcs e
        ldx #<ac_sq
        ldy #>ac_sq
        jmp FST0R
p1      inc ac_n
        bne n
        inc ac_n+1
n       ldx #<ac_sum
        ldy #>ac_sum
        jsr FLD1R
        jsr FADD
        bcs e
        ldx #<ac_sum
        ldy #>ac_sum
        jsr FST0R
        lda ac_fn               ; only MIN, MAX and RNG need the extremes
        cmp #TK_MIN
        beq ext
        cmp #TK_MAX
        beq ext
        cmp #TK_RNG
        beq ext
        rts
ext     lda ac_have
        bne cmp
        inc ac_have
        jsr mn
        jmp mx
cmp     ldx #<ac_v              ; v < min ?
        ldy #>ac_v
        jsr FLD0R
        ldx #<ac_min
        ldy #>ac_min
        jsr FLD1R
        jsr FSUB
        lda FR0
        bpl c2
        jsr mn
c2      ldx #<ac_v              ; v > max ?
        ldy #>ac_v
        jsr FLD0R
        ldx #<ac_max
        ldy #>ac_max
        jsr FLD1R
        jsr FSUB
        lda FR0
        bmi x
        beq x
        jmp mx
x       rts
e       jmp ev_soft
mn      ldx #<ac_v
        ldy #>ac_v
        jsr FLD0R
        ldx #<ac_min
        ldy #>ac_min
        jmp FST0R
mx      ldx #<ac_v
        ldy #>ac_v
        jsr FLD0R
        ldx #<ac_max
        ldy #>ac_max
        jmp FST0R
.endp

; ===========================================================================
; @NPV(range, interest): sum of p(k) / (1 + i)^k, k = 1, 2, ... along the range
; (a blank or text cell is a period with no payment)
.proc f_npv
        jsr arg_range
        jcs syn
        jsr push_rg
        lda #TK_COMMA
        jsr need
        jsr ev_add
        lda #TK_RP
        jsr need
        jsr pop_rg
        ldx #<c_one             ; d = 1 + i
        ldy #>c_one
        jsr FLD1R
        jsr FADD
        lda FR0
        beq e
        ldx #<np_d
        ldy #>np_d
        jsr FST0R
        ldx #<c_one             ; f = 1, s = 0
        ldy #>c_one
        jsr FLD0R
        ldx #<np_f
        ldy #>np_f
        jsr FST0R
        jsr ZFR0
        ldx #<np_s
        ldy #>np_s
        jsr FST0R
        jsr rg_first
lp      ldx #<np_f              ; f = f / d
        ldy #>np_f
        jsr FLD0R
        ldx #<np_d
        ldy #>np_d
        jsr FLD1R
        jsr FDIV
        bcs e
        ldx #<np_f
        ldy #>np_f
        jsr FST0R
        jsr cell_num
        bcs nx
        ldx #<np_f              ; s = s + v * f
        ldy #>np_f
        jsr FLD1R
        jsr FMUL
        bcs e
        ldx #<np_s
        ldy #>np_s
        jsr FLD1R
        jsr FADD
        bcs e
        ldx #<np_s
        ldy #>np_s
        jsr FST0R
nx      jsr rg_next
        bcc lp
        ldx #<np_s
        ldy #>np_s
        jmp FLD0R
e       jmp ev_soft
syn     jmp ev_syntax
.endp

; @LOOKUP(x, range, offset), as SynCalc 1985 does it (checked in SynCalc):
; walk the range while its numbers are not above x (a label ends the walk,
; blanks are passed over); the result is the cell offset columns to the right
; of the last one passed, or of the first cell if none was.
.proc f_look
        jsr ev_add
        jsr push0
        lda #TK_COMMA
        jsr need
        jsr arg_range
        jcs syn
        jsr push_rg
        lda #TK_COMMA
        jsr need
        jsr ev_add
        lda #TK_RP
        jsr need
        jsr pop_rg
        lda FR0
        jmi bad                 ; negative offset
        jsr FPI
        bcs bad
        lda FR0+1
        bne bad
        lda FR0
        sta lk_off
        jsr pop0
        ldx #<lk_x
        ldy #>lk_x
        jsr FST0R
        lda rg_c1               ; none passed: the first cell
        sta lk_c
        lda rg_r1
        sta lk_r
        jsr rg_first
lp      jsr cell_num
        bcc num
        jsr cell_exists         ; a label ends it; a blank is passed over
        bne done
        beq nx
num
        ldx #<lk_x              ; v - x > 0: past it
        ldy #>lk_x
        jsr FLD1R
        jsr FSUB
        lda FR0
        bmi hit
        bne done
hit     lda st_c
        sta lk_c
        lda st_r
        sta lk_r
nx      jsr rg_next
        bcc lp
done    lda lk_c                ; offset columns to the right
        clc
        adc lk_off
        bcs e
        sta st_c
        lda lk_r
        sta st_r
        jmp ref_value
bad     jsr pop0
e       jmp ev_soft
syn     jmp ev_syntax
.endp

push_rg ldx #<rg_c1
        ldy #>rg_c1
        lda #4
        jmp blk_push
pop_rg  ldx #<rg_c1
        ldy #>rg_c1
        lda #4
        jmp blk_pop

; blk_push / blk_pop: A bytes at X/Y onto / off the value stack
.proc blk_push
        stx sm+1
        sty sm+2
        sta n
        ldy #0
        ldx vsp
l       cpx #VSTACK_SZ
        bcs e
sm      lda $FFFF,y
        sta vstack,x
        inx
        iny
        cpy n
        bne l
        stx vsp
        rts
e       jmp ev_calc
n       dta 0
.endp
.proc blk_pop
        stx sm+1
        sty sm+2
        sta n
        lda vsp
        sec
        sbc n
        sta vsp
        tax
        ldy #0
l       lda vstack,x
sm      sta $FFFF,y
        inx
        iny
        cpy n
        bne l
        rts
n       dta 0
.endp

; ===========================================================================
; @IF condition THEN x ELSE y. The branch not taken is still read (so its
; syntax is checked) with ev_skip set, so it cannot make the cell an error.
.proc fn_if
        inc tp
        lda #0                  ; @IF (cond THEN x ELSE y), which SynCalc takes
        sta wrap
        ldx tp
        lda tbuf,x
        cmp #TK_LP
        bne nw
        jsr if_wrapped
        bcc nw
        inc tp
        inc wrap
nw      lda wrap
        pha
        jsr cond_or
        pha                     ; 1 = true
        lda #TK_THEN
        jsr need
        pla
        pha
        bne t1
        inc ev_skip
t1      jsr ev_add              ; x
        pla
        pha
        bne t2
        dec ev_skip
t2      jsr push0
        lda #TK_ELSE
        jsr need
        pla
        pha
        beq t3
        inc ev_skip
t3      jsr ev_add              ; y
        pla
        beq t4
        dec ev_skip
        jsr pop0                ; true: x
        jmp t5
t4      lda vsp                 ; false: y, drop x
        sec
        sbc #6
        sta vsp
t5      pla                     ; wrapped: the closing )
        beq x
        lda #TK_RP
        jmp need
x       rts
wrap    dta 0
.endp

; if_wrapped: does the ( at tp hold a THEN of its own (at its level, not a
; nested @IF's)? C set = yes
.proc if_wrapped
        ldx tp
        inx
        lda #1
        sta dp
        lda #0
        sta ifs
lp      lda tbuf,x
        cmp #TK_END
        beq no
        cmp #TK_NUM
        bne r
        txa
        clc
        adc #7
        tax
        jmp lp
r       cmp #TK_REL
        beq three
        cmp #TK_ABS
        bne o
three   inx
        inx
        inx
        jmp lp
o       cmp #TK_LP
        bne o2
        inc dp
        bne nx
o2      cmp #TK_RP
        bne o3
        dec dp
        beq no
        bne nx
o3      cmp #TK_IF
        bne o4
        inc ifs
        bne nx
o4      cmp #TK_THEN
        bne nx
        ldy dp
        cpy #1
        bne t
        ldy ifs
        beq yes
t       dec ifs
nx      inx
        jmp lp
yes     sec
        rts
no      clc
        rts
dp      dta 0
ifs     dta 0
.endp

; cond_or: and-terms joined by OR -> A = 1 true, 0 false
; (once true, the rest is read with ev_skip set)
.proc cond_or
        jsr cond_and
l       tay
        ldx tp
        lda tbuf,x
        cmp #TK_OR
        beq more
        tya
        rts
more    inc tp
        tya
        pha
        beq ev
        inc ev_skip
ev      jsr cond_and
        sta t
        pla
        beq f
        dec ev_skip
        lda #1
        jmp l
f       lda t
        jmp l
t       dta 0
.endp

; cond_and: NOT-terms joined by AND (binds tighter than OR, as in SynCalc)
.proc cond_and
        jsr cond_not
l       tay
        ldx tp
        lda tbuf,x
        cmp #TK_AND
        beq more
        tya
        rts
more    inc tp
        tya
        pha
        bne ev
        inc ev_skip             ; already false
ev      jsr cond_not
        sta t
        pla
        bne tr
        dec ev_skip
        lda #0
        jmp l
tr      lda t
        jmp l
t       dta 0
.endp

.proc cond_not
        ldx tp
        lda tbuf,x
        cmp #TK_NOT
        bne c
        inc tp
        jsr cond_not
        eor #1
        rts
c       jmp cond_prim
.endp

; cond_prim: ( condition ) or a comparison
.proc cond_prim
        ldx tp
        lda tbuf,x
        cmp #TK_LP
        bne rel
        jsr is_cond
        bcc rel
        inc tp
        jsr cond_or
        pha
        lda #TK_RP
        jsr need
        pla
        rts
rel     jsr ev_add
        ldx tp
        lda tbuf,x
        cmp #TK_EQ
        bcc syn
        cmp #TK_GT+1
        bcs syn
        pha
        inc tp
        jsr push0
        jsr ev_add
        jsr FMOVE               ; right
        jsr pop0                ; left
        jsr FSUB                ; left - right
        bcc ok
        jsr ev_soft
ok      pla
        tax
        lda FR0
        beq z
        bmi ng
        lda #2                  ; 2 = greater
        bne cm
z       lda #1                  ; 1 = equal
        bne cm
ng      lda #0                  ; 0 = less
cm      tay
        lda rel_lo-TK_EQ,x      ; which outcomes are true
        and bitv,y
        beq f
        lda #1
        rts
f       lda #0
        rts
syn     jmp ev_syntax
.endp
bitv    dta 1, 2, 4             ; less, equal, greater
;            =   <>  <=  >=  <   >
rel_lo  dta 2,  5,  3,  6,  1,  4

; is_cond: the ( at tp opens a condition (a comparison, AND, OR or NOT at its
; own level, not inside an @IF's condition) rather than an arithmetic group.
; C set = condition.
.proc is_cond
        ldx tp
        inx
        lda #1
        sta dp
        lda #0
        sta ifs
lp      lda tbuf,x
        cmp #TK_END
        beq no
        cmp #TK_NUM
        bne r
        txa
        clc
        adc #7
        tax
        jmp lp
r       cmp #TK_REL
        beq three
        cmp #TK_ABS
        bne o
three   inx
        inx
        inx
        jmp lp
o       cmp #TK_LP
        bne o2
        inc dp
        bne nx
o2      cmp #TK_RP
        bne o3
        dec dp
        beq no
        bne nx
o3      cmp #TK_IF
        bne o4
        inc ifs
        bne nx
o4      cmp #TK_THEN
        bne o5
        dec ifs
        jmp nx
o5      ldy dp                  ; only at this group's own level
        cpy #1
        bne nx
        ldy ifs
        bne nx
        cmp #TK_NOT
        beq yes
        cmp #TK_AND
        beq yes
        cmp #TK_OR
        beq yes
        cmp #TK_EQ
        bcc nx
        cmp #TK_GT+1
        bcc yes
nx      inx
        jmp lp
yes     sec
        rts
no      clc
        rts
dp      dta 0
ifs     dta 0
.endp

; ---------------------------------------------------------------------------
; work areas
rf_c    dta 0
rf_r    dta 0
rf_bad  dta 0
rg_c1   dta 0
rg_r1   dta 0
rg_c2   dta 0
rg_r2   dta 0
ac_blk                          ; statistics state, saved around nested use
ac_fn   dta 0
ac_start dta 0
ac_pass dta 0
ac_have dta 0
ac_n    dta a(0)
ac_sum  .ds 6
ac_min  .ds 6
ac_max  .ds 6
ac_mean .ds 6
ac_sq   .ds 6
AC_LEN  = * - ac_blk
ac_v    .ds 6
fa_a    .ds 6
fa_b    .ds 6
fa_c    .ds 6
np_d    .ds 6
np_f    .ds 6
np_s    .ds 6
lk_x    .ds 6
lk_off  dta 0
lk_hit  dta 0
lk_c    dta 0
lk_r    dta 0
sq_a    .ds 6
sq_y    .ds 6
tg_x    .ds 6
tg_r    .ds 6
tg_n    .ds 6
gr_u    .ds 6
tg_q    dta 0
tg_sign dta 0
tn_x    .ds 6
tn_c    .ds 6
at_x    .ds 6
at_d    .ds 6
at_sign dta 0
at_inv  dta 0
at_off  dta 0
as_x    .ds 6
as_sign dta 0
pl_z    .ds 6

        icl 'fconst.asm'
