; ---------------------------------------------------------------------------
; eval.asm - tokens back to text, evaluation, recalc (milestone 5)
; ---------------------------------------------------------------------------

; ===========================================================================
; detok: tokens in cellbuf -> text in ebuf/elen, for the cell (cur_c, cur_r).
; A formula whose text would not start like a value gets a leading +.
.proc detok
        lda cellbuf+3
        and #$7F
        sta dlen_t
        lda #0
        sta elen
        sta di
lp      ldx di
        cpx dlen_t
        bcc go
        jmp fin
go      lda cellbuf+REC_HDR,x
        bne n1
        jmp d_num
n1      cmp #TK_REL
        bne n2
        jmp d_rel
n2      cmp #TK_ABS
        bne n3
        jmp d_abs
n3      cmp #TK_NOT+1
        bcs unk
        asl @                   ; text from tok_txt
        tax
        lda tok_txt,x
        sta SRC
        lda tok_txt+1,x
        sta SRC+1
        ora SRC
        beq unk
        ldy #0
cp      lda (SRC),y
        beq nx
        sty t
        jsr dput
        ldy t
        iny
        bne cp
nx      inc di
        jmp lp
unk     lda #'?'
        jsr dput
        jmp nx
fin     lda elen                ; leading + if the text starts like a label
        beq x
        lda ebuf
        ldx #nvstart-1
v       cmp vstart,x
        beq x
        dex
        bpl v
        ldx elen
sh      lda ebuf-1,x
        sta ebuf,x
        dex
        bne sh
        lda #'+'
        sta ebuf
        inc elen
x       rts
t       dta 0
.endp
di      dta 0
dlen_t  dta 0

; dput: append ATASCII A to ebuf
.proc dput
        ldx elen
        cpx #MAX_LABEL
        bcs x
        sta ebuf,x
        inc elen
x       rts
.endp

; d_num: 00 + BCD -> the number as the OS prints it
.proc d_num
        ldx di
        ldy #0
c       lda cellbuf+REC_HDR+1,x
        sta FR0,y
        inx
        iny
        cpy #6
        bne c
        jsr FASC
        ldy #0
o       lda (INBUFF),y
        pha
        and #$7F
        sty t
        jsr dput
        ldy t
        iny
        pla
        bpl o
        lda di
        clc
        adc #7
        sta di
        jmp detok.lp
t       dta 0
.endp

; d_rel: 01 dr dc -> A1
.proc d_rel
        ldx di
        lda cur_r
        clc
        adc cellbuf+REC_HDR+1,x
        sta rd_row
        lda cur_c
        clc
        adc cellbuf+REC_HDR+2,x
        sta rd_col
        jsr d_addr
        lda di
        clc
        adc #3
        sta di
        jmp detok.lp
.endp

; d_abs: 02 r c -> [A1   (the ] is token 03)
.proc d_abs
        lda #'['
        jsr dput
        ldx di
        lda cellbuf+REC_HDR+1,x
        sta rd_row
        lda cellbuf+REC_HDR+2,x
        sta rd_col
        jsr d_addr
        lda di
        clc
        adc #3
        sta di
        jmp detok.lp
.endp

; d_addr: (rd_col, rd_row) -> column letters and row number; ??? if off the sheet
.proc d_addr
        lda rd_col
        cmp #SHEET_COLS
        bcs bad
        lda rd_row
        cmp #SHEET_ROWN
        bcs bad
        lda rd_col
        jsr colname
        lda cn_buf
        clc
        adc #$20                ; internal -> ATASCII
        jsr dput
        lda cn_len
        cmp #2
        bne r
        lda cn_buf+1
        clc
        adc #$20
        jsr dput
r       lda rd_row
        clc
        adc #1
        sta NUM
        lda #0
        sta NUM+1
        jsr num_dec
        ldx #0
d       stx t
        lda dbuf,x
        clc
        adc #$20
        jsr dput
        ldx t
        inx
        cpx dlen
        bne d
        rts
bad     lda #'?'
        jsr dput
        lda #'?'
        jsr dput
        lda #'?'
        jmp dput
t       dta 0
.endp

; ===========================================================================
; evaluate: tokens in tbuf (tlen) for cell (ev_c, ev_r) -> FR0, ev_err.
; Recursive descent; an error anywhere unwinds straight back to the caller.
.proc evaluate
        ldx tlen
        lda #TK_END
        sta tbuf,x
        lda #0
        sta tp
        sta vsp
        sta ev_err
        sta ev_skip
        tsx
        stx ev_sp
        jsr ev_add
        ldx tp                  ; the whole formula must have been used
        lda tbuf,x
        cmp #TK_END
        beq ok
        lda #ERR_SYNTAX
        sta ev_err
ok      rts
.endp

; ev_calc / ev_syntax: give up on this formula, back to evaluate's caller
ev_calc lda #ERR_CALC
        bne ev_fail
ev_syntax
        lda #ERR_SYNTAX
ev_fail sta ev_err
        ldx ev_sp
        txs
        rts

; ev_soft: a calculation error. Normally the formula gives up (E); inside an
; @IF branch that is not taken it carries on with 0, so the branch is still
; checked for syntax but cannot make the cell E.
.proc ev_soft
        lda ev_skip
        bne s
        jmp ev_calc
s       jmp ZFR0
.endp

; ev_add: term { (+|-) term }
.proc ev_add
        tsx                     ; too deeply nested for the 6502 stack: error
        cpx #$60
        bcs ok
        jmp ev_calc
ok      jsr ev_mul
lp      ldx tp
        lda tbuf,x
        cmp #TK_ADD
        beq op
        cmp #TK_SUB
        beq op
        rts
op      pha
        inc tp
        jsr push0
        jsr ev_mul
        jsr FMOVE               ; right -> FR1
        jsr pop0                ; left -> FR0
        pla
        cmp #TK_ADD
        bne s
        jsr FADD
        jmp c
s       jsr FSUB
c       bcc lp2
        jsr ev_soft
lp2     jmp lp
.endp

; ev_mul: power { (*|/) power }
.proc ev_mul
        jsr ev_pow
lp      ldx tp
        lda tbuf,x
        cmp #TK_MUL
        beq op
        cmp #TK_DIV
        beq op
        rts
op      pha
        inc tp
        jsr push0
        jsr ev_pow
        jsr FMOVE
        jsr pop0
        pla
        cmp #TK_MUL
        bne d
        jsr FMUL
        jmp c
d       lda FR1                 ; dividing by zero
        beq e
        jsr FDIV
c       bcc lp2
e       jsr ev_soft
lp2     jmp lp
.endp

; ev_pow: unary { ^ unary }
.proc ev_pow
        jsr ev_unary
lp      ldx tp
        lda tbuf,x
        cmp #TK_POW
        beq op
        rts
op      inc tp
        jsr push0
        jsr ev_unary
        ldx #<pw_y
        ldy #>pw_y
        jsr FST0R
        jsr pop0
        jsr fpow
        bcc lp2
        jsr ev_soft
lp2     jmp lp
.endp

; ev_unary: - or + in front
.proc ev_unary
        ldx tp
        lda tbuf,x
        cmp #TK_NEG
        beq neg
        cmp #TK_PLUS
        beq pls
        jmp ev_prim
neg     inc tp
        jsr ev_unary
        lda FR0
        beq x
        eor #$80
        sta FR0
x       rts
pls     inc tp
        jmp ev_unary
.endp

; ev_prim: number, reference, ( expression ), function
.proc ev_prim
        ldx tp
        lda tbuf,x
        bne n1
        ldy #0                  ; number
c       lda tbuf+1,x
        sta FR0,y
        inx
        iny
        cpy #6
        bne c
        lda tp
        clc
        adc #7
        sta tp
        rts
n1      cmp #TK_REL
        bne n2
        lda ev_r                ; relative reference
        clc
        adc tbuf+1,x
        sta st_r
        lda ev_c
        clc
        adc tbuf+2,x
        sta st_c
        lda tp
        clc
        adc #3
        sta tp
        jmp ref_value
n2      cmp #TK_ABS
        bne n3
        lda tbuf+3,x            ; [A1]
        cmp #TK_ABSE
        bne syn
        lda tbuf+1,x
        sta st_r
        lda tbuf+2,x
        sta st_c
        lda tp
        clc
        adc #4
        sta tp
        jmp ref_value
n3      cmp #TK_LP
        bne n4
        inc tp
        jsr ev_add
        ldx tp
        lda tbuf,x
        cmp #TK_RP
        bne syn
        inc tp
        rts
n4      jmp ev_func             ; functions and @IF (fn.asm)
syn     jmp ev_syntax
.endp

; ref_value: value of cell (st_c, st_r) -> FR0; an error there is an error here
.proc ref_value
        lda st_c
        cmp #SHEET_COLS
        bcs e
        lda st_r
        cmp #SHEET_ROWN
        bcs e
        jsr cell_value
        bcs e
        rts
e       jmp ev_soft
.endp

; fpow: FR0 ^ pw_y -> FR0. C set = error
.proc fpow
        lda FR0
        bne nz
        jsr ZFR0                ; 0 ^ y = 0
        clc
        rts
nz      jsr whole               ; y a whole number below 10000?
        bcs gen
        jmp ipow
gen     lda FR0
        and #$80
        sta neg
        lda FR0
        and #$7F
        sta FR0
        jsr LOG
        bcs x
        ldx #<pw_y
        ldy #>pw_y
        jsr FLD1R
        jsr FMUL
        bcs x
        jsr EXP
        bcs x
        lda neg
        beq ok
        ldx #<pw_r              ; negative base: y must be a whole number
        ldy #>pw_r
        jsr FST0R
        ldx #<pw_y
        ldy #>pw_y
        jsr FLD0R
        lda FR0
        and #$7F
        sta FR0
        jsr FPI
        bcs x
        lda FR0
        and #1
        sta odd
        jsr IFP
        ldx #<pw_y
        ldy #>pw_y
        jsr FLD1R
        lda FR1
        and #$7F
        sta FR1
        jsr FSUB
        lda FR0
        bne bad
        ldx #<pw_r
        ldy #>pw_r
        jsr FLD0R
        lda odd
        beq ok
        lda FR0
        eor #$80
        sta FR0
ok      clc
x       rts
bad     sec
        rts
neg     dta 0
odd     dta 0
.endp

; ipow: FR0 ^ n for whole n (pw_y, 1..99 either sign), by repeated squaring:
; exact, and much quicker than logarithms
.proc ipow
        ldx #<pw_b              ; base
        ldy #>pw_b
        jsr FST0R
        ldx #<pw_y              ; |y| -> n (16 bits)
        ldy #>pw_y
        jsr FLD0R
        lda FR0
        and #$7F
        sta FR0
        jsr FPI
        lda FR0
        sta n
        lda FR0+1
        sta n+1
        ldx #<c_one             ; result = 1
        ldy #>c_one
        jsr FLD0R
        ldx #<pw_r
        ldy #>pw_r
        jsr FST0R
lp      lsr n+1
        ror n
        bcc sq
        ldx #<pw_r              ; result = result * base
        ldy #>pw_r
        jsr FLD0R
        ldx #<pw_b
        ldy #>pw_b
        jsr FLD1R
        jsr FMUL
        bcs x
        ldx #<pw_r
        ldy #>pw_r
        jsr FST0R
sq      lda n
        ora n+1
        beq done
        ldx #<pw_b              ; base = base * base
        ldy #>pw_b
        jsr FLD0R
        jsr FMOVE
        jsr FMUL
        bcs x
        ldx #<pw_b
        ldy #>pw_b
        jsr FST0R
        jmp lp
done    ldx #<pw_r
        ldy #>pw_r
        jsr FLD0R
        lda pw_y                ; negative power: 1 / result
        bpl ok
        lda FR0
        beq bad
        jsr FMOVE
        ldx #<c_one
        ldy #>c_one
        jsr FLD0R
        jmp FDIV
ok      clc
x       rts
bad     sec
        rts
n       dta 0, 0
.endp

; whole: C clear if pw_y is a whole number below 10000 (either sign)
.proc whole
        lda pw_y
        and #$7F
        ldx #2                  ; from which byte the rest must be 0
        cmp #$40
        beq z
        inx
        cmp #$41
        bne no
z       lda pw_y,x
        bne no
        inx
        cpx #6
        bne z
        clc
        rts
no      sec
        rts
.endp

; push0 / pop0: value stack for intermediate results
.proc push0
        ldx vsp
        cpx #VSTACK_SZ
        bcs e
        ldy #0
c       lda FR0,y
        sta vstack,x
        inx
        iny
        cpy #6
        bne c
        stx vsp
        rts
e       jmp ev_calc
.endp

.proc pop0
        lda vsp
        sec
        sbc #6
        sta vsp
        tax
        ldy #0
c       lda vstack,x
        sta FR0,y
        inx
        iny
        cpy #6
        bne c
        rts
.endp
VSTACK_SZ = 240

; cell_value: value of (st_c, st_r) -> FR0 (empty or label = 0). A cell
; showing E counts as 0, as in SynCalc 1985 (checked there: +A1+1 is 1
; when A1 is 1/0). C is always clear.
.proc cell_value
        jsr idx_ptr
        ldy #0
        lda (PTR),y
        sta cp
        iny
        lda (PTR),y
        sta cp+1
        ora cp
        beq zero
        jsr para_ptr
        ldy #0
        lda (PTR),y
        and #$C0
        cmp #$80
        bne zero
        ldy #2
        lda (PTR),y
        and #$20
        bne zero
        ldy #4
c       lda (PTR),y
        sta FR0-4,y
        iny
        cpy #10
        bne c
        clc
        rts
zero    jsr ZFR0
        clc
        rts
.endp

; ===========================================================================
; recalc: every formula once, by columns (SynCalc's default) or by rows,
; over the used part of the sheet. Values and the error bit go back into
; each cell's record.
.proc recalc
        lda used_c
        bne go
        rts
go      lda #0
        sta rc_a
o       lda #0
        sta rc_b
i       lda by_rows
        bne rows
        lda rc_a                ; by columns: a = column, b = row
        sta st_c
        lda rc_b
        sta st_r
        jmp one
rows    lda rc_a                ; by rows: a = row, b = column
        sta st_r
        lda rc_b
        sta st_c
one     jsr recalc_cell
        inc rc_b
        lda by_rows
        bne ri
        lda rc_b
        cmp used_r
        bcc i
        bcs on
ri      lda rc_b
        cmp used_c
        bcc i
on      inc rc_a
        lda by_rows
        bne ro
        lda rc_a
        cmp used_c
        bcc o
        jmp map_screen
ro      lda rc_a
        cmp used_r
        bcc o
        jmp map_screen
.endp
rc_a    dta 0
rc_b    dta 0
by_rows dta 0                   ; 0 = by columns (default), 1 = by rows
auto_on dta 1                   ; 1 = recalculate after each entry, 0 = manual
force   dta 0                   ; 1 = recalc protected values too (Force)

; recalc_cell: (st_c, st_r) if it holds a formula (not a plain number)
.proc recalc_cell
        jsr idx_ptr
        ldy #0
        lda (PTR),y
        sta cp
        iny
        lda (PTR),y
        sta cp+1
        ora cp
        bne have
        rts
have    jsr para_ptr
        ldy #0
        lda (PTR),y
        and #$C0
        cmp #$80
        beq num
        rts
num     ldy #2                  ; a protected value keeps its value, unless Force
        lda (PTR),y
        and #$08
        beq calc
        lda force
        bne calc
        rts
calc    ldy #3
        lda (PTR),y
        and #$7F
        sta tlen
        ldy #REC_HDR            ; 00 + BCD (7 bytes): a plain number
        lda (PTR),y
        bne neg
        lda tlen
        cmp #7
        bne copy
        rts
neg     cmp #TK_NEG             ; 19 00 + BCD (8 bytes): a plain negative number
        bne copy
        lda tlen
        cmp #8
        bne copy
        iny
        lda (PTR),y
        bne copy
        rts
copy    ldy #REC_HDR            ; tokens -> tbuf
        ldx #0
cp2     cpx tlen
        beq cp3
        lda (PTR),y
        sta tbuf,x
        iny
        inx
        bne cp2
cp3     lda cp
        sta rc_cp
        lda cp+1
        sta rc_cp+1
        lda st_c
        sta ev_c
        lda st_r
        sta ev_r
        jsr evaluate
        lda ev_c
        sta st_c
        lda ev_r
        sta st_r
        lda rc_cp
        sta cp
        lda rc_cp+1
        sta cp+1
        jsr para_ptr
        jmp store_result
.endp
rc_cp   dta a(0)

; store_result: FR0 / ev_err into the record at PTR (value field, error bit)
.proc store_result
        ldy #2
        lda (PTR),y
        and #$DF
        ldx ev_err
        beq ok
        ora #$20
        sta (PTR),y
        jsr ZFR0
        jmp v
ok      sta (PTR),y
v       ldy #4
c       lda FR0-4,y
        sta (PTR),y
        iny
        cpy #10
        bne c
        rts
.endp

; ---------------------------------------------------------------------------
tbuf    .ds 128
tlen    dta 0
tp      dta 0
ti      dta 0
operand dta 0
ev_c    dta 0
ev_r    dta 0
ev_err  dta 0
ev_sp   dta 0
ev_skip dta 0                   ; > 0 while evaluating an @IF branch not taken
vsp     dta 0
wbuf    .ds 8
wlen    dta 0
rd_row  dta 0
rd_col  dta 0
pw_y    .ds 6
pw_r    .ds 6
pw_b    .ds 6
vstack  .ds VSTACK_SZ

        icl 'fn.asm'
        icl 'tokdata.asm'
