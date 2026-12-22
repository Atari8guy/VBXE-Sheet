; ---------------------------------------------------------------------------
; formula.asm - formulas: text <-> SynCalc tokens, evaluation, recalc (milestone 5)
;
; Formulas are kept exactly as SynCalc stores them (see tokdata.asm), with
; cell references relative to the formula's own cell. A typed number is a
; formula of one number token, as in SynCalc.
; ---------------------------------------------------------------------------

; OS floating point package
IFP     = $D9AA                 ; integer in FR0 (2 bytes) -> FR0
FPI     = $D9D2                 ; FR0 -> integer in FR0 (2 bytes), C set = too big
ZFR0    = $DA44                 ; FR0 = 0
FSUB    = $DA60                 ; FR0 = FR0 - FR1
FADD    = $DA66                 ; FR0 = FR0 + FR1
FMUL    = fp_mul            ; (fp.asm; the OS's is at $DADB)                 ; FR0 = FR0 * FR1
FDIV    = fp_div            ; (fp.asm; the OS's is at $DB28)                 ; FR0 = FR0 / FR1
FLD0R   = $DD89                 ; FR0 = 6 bytes at (X lo, Y hi)
FLD1R   = $DD98                 ; FR1 = 6 bytes at (X lo, Y hi)
FST0R   = $DDA7                 ; 6 bytes at (X lo, Y hi) = FR0
FMOVE   = $DDB6                 ; FR1 = FR0
EXP     = $DDC0                 ; FR0 = e ^ FR0
EXP10   = $DDCC                 ; FR0 = 10 ^ FR0
LOG     = $DECD                 ; FR0 = ln FR0
LOG10   = $DED1                 ; FR0 = log10 FR0
FR1     = $E0

ERR_OK     = 0
ERR_SYNTAX = 1
ERR_CALC   = 2

; ===========================================================================
; tokenize: ebuf (elen chars) -> tbuf (tlen tokens), references relative to
; (cur_c, cur_r). C set = syntax error.
.proc tokenize
        lda #0
        sta ti
        sta tlen
        sta operand
        lda ebuf                ; the + that starts a value is not stored
        cmp #'+'
        bne lp
        inc ti
lp      ldx ti
        cpx elen
        bcc more
        clc
        rts
more    lda ebuf,x
        cmp #' '
        bne n1
        inc ti
        jmp lp
n1      cmp #'@'
        bne n2
        jmp t_func
n2      cmp #'['
        bne n3
        jmp t_abs
n3      jsr upper
        cmp #'A'
        bcc n4
        cmp #'Z'+1
        bcs n4
        jmp t_word
n4      cmp #'.'
        beq num
        cmp #'0'
        bcc ops
        cmp #'9'+1
        bcs ops
num     jmp t_num
ops     inc ti
        ldy operand
        ldx #0
        cmp #'+'
        bne o1
        lda #TK_PLUS            ; unary unless after an operand
        cpy #0
        beq e0
        lda #TK_ADD
        bne e0
o1      cmp #'-'
        bne o2
        lda #TK_NEG
        cpy #0
        beq e0
        lda #TK_SUB
        bne e0
o2      ldx #nsym-1
o3      cmp symch,x
        beq o4
        dex
        bpl o3
        cmp #'<'
        bne o5
        ldx ti                  ; <  <>  <=
        lda ebuf,x
        ldy #TK_NE
        cmp #'>'
        beq two
        ldy #TK_LE
        cmp #'='
        beq two
        lda #TK_LT
        bne e0
o5      cmp #'>'
        bne o6
        ldx ti                  ; >  >=
        lda ebuf,x
        ldy #TK_GE
        cmp #'='
        beq two
        lda #TK_GT
        bne e0
o6      cmp #'='
        bne bad
        lda #TK_EQ
        bne e0
two     inc ti
        tya
        bne e0
o4      lda symop,x             ; operand state after it in symnext
        pha
        lda symnext,x
        sta operand
        pla
        jsr emit
        bcs bad
        jmp lp
e0      ldx #0
        stx operand
        jsr emit
        bcs bad
        jmp lp
bad     sec
        rts
.endp
symch   dta c'*/^(),:'
nsym    = * - symch
symop   dta TK_MUL, TK_DIV, TK_POW, TK_LP, TK_RP, TK_COMMA, TK_COLON
symnext dta 0, 0, 0, 0, 1, 0, 0

; emit: A -> tbuf[tlen++]. C set = formula too long
.proc emit
        ldx tlen
        cpx #MAX_TOKENS
        bcs full
        sta tbuf,x
        inc tlen
        clc
full    rts
.endp
MAX_TOKENS = 120

; upper: A to upper case if it is a letter
.proc upper
        cmp #'a'
        bcc x
        cmp #'z'+1
        bcs x
        and #$DF
x       rts
.endp

; t_func: @NAME -> function token (or @IF)
.proc t_func
        inc ti
        jsr read_word
        ldx #<fn_tab
        ldy #>fn_tab
        jsr find_word
        bcs bad
        pha
        ldx #0                  ; @PI is a value; the others want ( next
        cmp #TK_PI
        bne o
        inx
o       stx operand
        pla
        jsr emit
        bcs bad
        jmp tokenize.lp
bad     jmp tokenize.bad
.endp

; t_word: A1-style reference, or AND / OR / THEN / ELSE / NOT
.proc t_word
        jsr read_word
        ldx ti
        lda ebuf,x
        cmp #'0'
        bcc kw
        cmp #'9'+1
        bcs kw
        jsr word_col            ; letters + digits: a cell reference
        bcs bad
        jsr read_row
        bcs bad
        lda #TK_REL
        jsr emit
        bcs bad
        lda rd_row
        sec
        sbc cur_r
        jsr emit
        bcs bad
        lda rd_col
        sec
        sbc cur_c
        jsr emit
        bcs bad
        lda #1
        sta operand
        jmp tokenize.lp
kw      ldx #<word_tab
        ldy #>word_tab
        jsr find_word
        bcs bad
        ldx #0
        stx operand
        jsr emit
        bcs bad
        jmp tokenize.lp
bad     jmp tokenize.bad
.endp

; t_abs: [A1] -> 02 row col 03 (absolute, 0-based)
.proc t_abs
        inc ti
        jsr read_word
        jsr word_col
        bcs bad
        jsr read_row
        bcs bad
        ldx ti
        lda ebuf,x
        cmp #']'
        bne bad
        inc ti
        lda #TK_ABS
        jsr emit
        bcs bad
        lda rd_row
        jsr emit
        bcs bad
        lda rd_col
        jsr emit
        bcs bad
        lda #TK_ABSE
        jsr emit
        bcs bad
        lda #1
        sta operand
        jmp tokenize.lp
bad     jmp tokenize.bad
.endp

; t_num: a number, read by the OS -> 00 + 6-byte BCD
.proc t_num
        ldx elen
        lda #$9B
        sta ebuf,x
        lda #<ebuf
        sta INBUFF
        lda #>ebuf
        sta INBUFF+1
        lda ti
        sta CIX
        jsr AFP
        bcs bad
        lda CIX
        sta ti
        lda #TK_NUM
        jsr emit
        bcs bad
        ldx #0
c       stx t
        lda FR0,x
        jsr emit
        bcs bad
        ldx t
        inx
        cpx #6
        bne c
        lda #1
        sta operand
        jmp tokenize.lp
bad     jmp tokenize.bad
t       dta 0
.endp

; read_word: letters at ti -> wbuf (upper case), wlen
.proc read_word
        ldy #0
lp      ldx ti
        cpx elen
        bcs done
        lda ebuf,x
        jsr upper
        cmp #'A'
        bcc done
        cmp #'Z'+1
        bcs done
        cpy #8
        bcs done
        sta wbuf,y
        iny
        inc ti
        bne lp
done    sty wlen
        rts
.endp

; word_col: wbuf as a column name (A-DX) -> rd_col. C set = not a column
.proc word_col
        lda wlen
        cmp #1
        bne two
        lda wbuf
        sec
        sbc #'A'
        sta rd_col
        clc
        rts
two     cmp #2
        bne bad
        lda wbuf                ; (first - 'A' + 1) * 26 + second - 'A'
        sec
        sbc #'A'-1
        sta t
        lda #0
        ldx t
m       clc
        adc #26
        bcs bad
        dex
        bne m
        sta t
        lda wbuf+1
        sec
        sbc #'A'
        clc
        adc t
        bcs bad
        cmp #SHEET_COLS
        bcs bad
        sta rd_col
        clc
        rts
bad     sec
        rts
t       dta 0
.endp

; read_row: digits at ti -> rd_row (0-based). C set = not 1-255
.proc read_row
        lda #0
        sta v
        sta v+1
        ldx ti
lp      lda ebuf,x
        cmp #'0'
        bcc done
        cmp #'9'+1
        bcs done
        sec
        sbc #'0'
        pha
        lda v                   ; v = v * 10 + digit
        asl @
        sta t
        lda v+1
        rol @
        sta t+1
        asl t
        rol t+1
        lda t
        clc
        adc v
        sta t
        lda t+1
        adc v+1
        sta t+1
        asl t
        rol t+1
        pla
        clc
        adc t
        sta v
        lda t+1
        adc #0
        sta v+1
        inx
        cpx elen
        bcc lp
done    stx ti
        lda v+1
        bne bad
        lda v
        beq bad
        sec
        sbc #1
        sta rd_row
        clc
        rts
bad     sec
        rts
v       dta a(0)
t       dta a(0)
.endp

; find_word: wbuf/wlen in the table at (X lo, Y hi) -> token in A. C set = none
.proc find_word
        stx SRC
        sty SRC+1
lp      ldy #0
        lda (SRC),y
        beq none
        cmp wlen
        bne skip
        tax
        ldy #1
c       lda (SRC),y
        cmp wbuf-1,y
        bne skip
        iny
        dex
        bne c
        lda (SRC),y             ; the token follows the name
        clc
        rts
skip    ldy #0                  ; next entry: length byte + name + token
        lda (SRC),y
        clc
        adc #2
        adc SRC
        sta SRC
        bcc lp
        inc SRC+1
        bne lp
none    sec
        rts
.endp

        icl 'eval.asm'
