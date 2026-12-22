; ---------------------------------------------------------------------------
; numfmt.asm - a number as SynCalc 1985 shows it (milestone 7), checked
; against SynCalc itself for every format:
;   fixed: precision = decimals            1234.50   0.00 (never -0.00)
;   floating: precision = significant figures, at least one decimal
;             1234.5 (P4)  0.004000 (P4)  0.000 (P4)  1234567.9 (P4)
;   scientific: precision = significant figures      1.23+03  4.00-03
;   engineering: the same, exponent a multiple of 3   1.235+03
;   commas between thousands, $ in front, % after (value x 100)
;   sign: -$1,234.50   ($1,234.50) with a space after positives   1234.50 CR / DR
; Rounding is done the way SynCalc does it: half a unit is added with the
; OS's FADD, then digits are cut.
; ---------------------------------------------------------------------------

; fmt_val: the number in cellbuf -> nbuf (internal codes), nlen ($FF = too big)
.proc fmt_val
        lda #0
        sta n2
        sta nz
        sta nlen
        lda cellbuf
        lsr @
        lsr @
        and #$0F
        sta prec
        lda cellbuf+1
        sta f1v
        ldx #5
c       lda cellbuf+4,x
        sta FR0,x
        dex
        bpl c
        lda FR0
        and #$80
        sta neg
        lda FR0
        and #$7F
        sta FR0
        lda f1v                 ; percent: shown x 100
        and #$08
        beq np
        ldx #<c_100
        ldy #>c_100
        jsr FLD1R
        jsr FMUL
        bcc np
        jmp big
np      jsr digits
        lda f1v                 ; the power of ten of the last digit shown -> r
        and #$C0
        sta mode
        beq fixed
        cmp #$40
        beq float
        jsr sig_p               ; scientific, engineering: P significant
        lda e10
        sec
        sbc pp
        clc
        adc #1
        jmp rnd
float   jsr sig_p
        lda FR0
        bne fl1
        ldx pp                  ; zero: P-1 decimals
        dex
        stx decs
        jmp build
fl1     lda e10
        bmi fsm
        lda pp                  ; 1 or more: P figures, at least 1 decimal
        clc
        sbc e10                 ; P - e10 - 1
        bmi one
        bne fd
one     lda #1
fd      sta decs
        jmp neg_r
fsm     lda e10                 ; below 1: P figures after the zeros
        sec
        sbc pp
        clc
        adc #1
        sta t
        lda #0
        sec
        sbc t
        sta decs
        jmp neg_r
fixed   lda prec
        sta decs
neg_r   lda #0
        sec
        sbc decs
rnd     sta r                   ; add half a unit at r - 1
        lda FR0
        beq build
        lda r
        sec
        sbc #1
        sta t
        ldx #5
        lda #0
z1      sta FR1,x
        dex
        bpl z1
        lda t
        cmp #$80
        ror @
        clc
        adc #$40
        sta FR1
        lda t
        and #1
        beq ev
        lda #$50
        bne m1
ev      lda #$05
m1      sta FR1+1
        jsr FADD
        bcc rd
        jmp big
rd      jsr digits

build   lda mode                ; --- the figures, into nb2
        cmp #$80
        bcc fx
        jmp expo
fx      lda e10                 ; integer part
        bpl ip
        lda #$10
        jsr put
        jmp dp
ip      cmp #38
        bcc ip2
        jmp big
ip2     sta p
il      lda p
        jsr dig
        lda f1v                 ; commas between thousands
        and #$20
        beq ic
        lda p
        beq ic
        jsr mod3
        bne ic
        lda #$0C                ; internal ','
        jsr put
ic      dec p
        bpl il
dp      lda decs
        jeq tail
        lda #$0E                ; internal '.'
        jsr put
        lda #$FF
        sta p
dl      lda p
        jsr dig
        dec p
        lda #0
        sec
        sbc p                   ; -p = decimals done + 1
        sec
        sbc #1
        cmp decs
        bcc dl
        jmp tail

expo    lda #0                  ; scientific / engineering
        sta k
        lda mode
        cmp #$C0
        bne ex1
        lda e10                 ; engineering: e10 - k, a multiple of 3
        clc
        adc #99
        jsr mod3
        sta k
ex1     lda #0
        sta i
ei      ldx i                   ; whole digits: dg[0..k]
        lda dg,x
        jsr dput
        inc i
        lda i
        cmp k
        bcc ei
        beq ei
        lda pp                  ; the rest of the P figures after a point
        sec
        sbc i
        beq ee
        bcc ee
        sta t
        lda #$0E
        jsr put
ef      ldx i
        cpx #10
        bcs ez
        lda dg,x
        jmp ed
ez      lda #0
ed      jsr dput
        inc i
        dec t
        bne ef
ee      lda e10                 ; exponent: sign and two digits
        sec
        sbc k
        ldx #$0B                ; internal '+'
        cmp #$80
        bcc ep
        eor #$FF
        clc
        adc #1
        ldx #$0D                ; internal '-'
ep      sta t
        txa
        jsr put
        ldx #0
e10s    lda t
        cmp #10
        bcc e1
        sbc #10
        sta t
        inx
        bne e10s
e1      txa
        ora #$10
        jsr put
        lda t
        ora #$10
        jsr put

tail    lda neg                 ; --- sign, $ and % around the figures
        beq pos
        lda nz                  ; nothing but zeros shown: no sign
        bne isn
pos     lda #0
        sta neg
isn     lda f1v
        and #$03
        sta sg
        lda neg
        beq nd
        lda #$0D                ; '-'
        ldx sg
        cpx #2
        bcc pf
        bne nd                  ; DR/CR: no sign in front
        lda #$08                ; '('
pf      jsr put_n
nd      lda f1v
        and #$10
        beq nd2
        lda #$04                ; '$'
        jsr put_n
nd2     ldx #0                  ; the figures
fc      cpx n2
        beq fe
        lda nb2,x
        stx t
        jsr put_n
        ldx t
        inx
        bne fc
fe      lda f1v
        and #$08
        beq nper
        lda #$05                ; '%'
        jsr put_n
nper    lda sg
        cmp #2
        bne dc
        lda #0                  ; parentheses: ')' or a space
        ldx neg
        beq pa
        lda #$09                ; ')'
pa      jmp put_n
dc      cmp #3
        bne x
        lda #0                  ; DR / CR
        jsr put_n
        lda #$24                ; D
        ldx #$32                ; R
        ldy neg
        beq dr
        lda #$23                ; C
dr      stx t
        jsr put_n
        lda t
        jmp put_n
x       rts
big     lda #$FF
        sta nlen
        rts

; put: A to the figures (nb2); put_n: A to nbuf. Too long: nlen = $FF
put     ldx n2
        cpx #40
        bcs pfull
        sta nb2,x
        inc n2
        rts
put_n   ldx nlen
        cpx #40
        bcs pfull
        sta nbuf,x
        inc nlen
        rts
pfull   pla                     ; give up: too long for any column
        pla
        jmp big

; dput: digit A as a figure; dig: the digit at power of ten A
dput    beq dz
        inc nz
dz      ora #$10
        jmp put
dig     sta t2
        lda e10
        sec
        sbc t2
        cmp #10
        bcs d0
        tax
        lda dg,x
        jmp dput
d0      lda #0
        jmp dput

; sig_p: pp = significant figures (precision, at least 1)
sig_p   lda prec
        bne sp1
        lda #1
sp1     sta pp
        rts

; mod3: A mod 3 (A = 0..197)
mod3    sec
m3      sbc #3
        bcs m3
        adc #3
        rts

prec    dta 0
f1v     dta 0
neg     dta 0
nz      dta 0
mode    dta 0
pp      dta 0
decs    dta 0
r       dta 0
p       dta 0
k       dta 0
i       dta 0
sg      dta 0
t       dta 0
t2      dta 0
n2      dta 0
.endp

; digits: FR0 (not negative) -> dg[0..9] (first figure first), e10 = the
; power of ten of dg[0]. Zero: all 0, e10 = 0.
.proc digits
        ldx #9
        lda #0
c       sta dg,x
        dex
        bpl c
        sta e10
        lda FR0
        beq x
        sec
        sbc #$40
        asl @
        sta e10
        ldx #0                  ; digit index
        ldy #1                  ; byte
        lda FR0+1
        cmp #$10
        bcc lo                  ; first pair has one figure
        inc e10
hi      lda FR0,y
        lsr @
        lsr @
        lsr @
        lsr @
        sta dg,x
        inx
lo      lda FR0,y
        and #$0F
        sta dg,x
        inx
        iny
        cpy #6
        bcc hi
x       rts
.endp

c_100   dta $41,$01,$00,$00,$00,$00
dg      .ds 10
e10     dta 0
nb2     .ds 40
