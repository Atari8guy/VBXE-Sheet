; ---------------------------------------------------------------------------
; cmd1.asm - overlay OV_CMD1 (milestone 7): the Format menu, Global Format,
; Global Unformat, Global Width, Command Width and Go to.
;
; Format options use SynCalc's letters: Justify L C R, Number . F S E,
; Sign - ( D, Protect V (value) O (entry), Unformat $ , % V O.
; A Format command applies to the selected cells (or the cursor's cell) and
; marks them as individually formatted; empty cells get a format-only record
; so what is typed there later takes it. Global Format changes the global
; format and every cell not individually formatted, as SynCalc does.
; ---------------------------------------------------------------------------

; x_fmt: Format menu item fmt_op (0-9)
.proc x_fmt
        ldx fmt_op
        lda fm_ops,x
        jsr get_op
        bcs x
        jsr range_go
x       rts
.endp
fm_ops  dta c'JMP$,%NSXU'

; x_gfmt: Global > Format: which option, then its value
.proc x_gfmt
        lda #<s_gopt
        ldx #>s_gopt
        ldy #k_gopt-k_tab
        jsr pick
        bcs x
        jsr get_op
        bcs x
        jmp global_go
x       rts
.endp

; x_gunf: Global > Unformat
.proc x_gunf
        lda #'U'
        jsr get_op
        bcs x
        jmp global_go
x       rts
.endp

; get_op: option letter A -> op, val (asking for the value). C set = Esc
.proc get_op
        sta op
        cmp #'J'
        bne n1
        lda #<s_just
        ldx #>s_just
        ldy #k_just-k_tab
        jmp pk
n1      cmp #'N'
        bne n2
        lda #<s_numt
        ldx #>s_numt
        ldy #k_numt-k_tab
        jmp pk
n2      cmp #'S'
        bne n3
        lda #<s_sign
        ldx #>s_sign
        ldy #k_sign-k_tab
        jmp pk
n3      cmp #'X'
        bne n4
        lda #<s_protq
        ldx #>s_protq
        ldy #k_prot-k_tab
        jsr pick
        bcs x
        sta op                  ; V or O
        clc
        rts
n4      cmp #'U'
        bne n5
        lda #<s_unf
        ldx #>s_unf
        ldy #k_unf-k_tab
        jmp pk
n5      cmp #'M'
        bne n6
        lda #<s_marg
        ldx #>s_marg
        ldy #7
        jmp num
n6      cmp #'P'
        bne ok
        lda #<s_prec
        ldx #>s_prec
        ldy #10
num     jsr ask_num
        bcs x
        sta val
ok      clc
x       rts
pk      jsr pick
        bcs x
        sta val
        clc
        rts
.endp

; fmt_one: apply op/val to the format bytes in cellbuf (+0 flag, +1, +2, +3)
.proc fmt_one
        lda op
        cmp #'J'
        bne n1
        lda val
        ldx #$40
        cmp #'L'
        beq j1
        ldx #$80
        cmp #'C'
        beq j1
        ldx #0
j1      stx t
        lda cellbuf+2
        and #$3F
        ora t
        sta cellbuf+2
        rts
n1      cmp #'M'
        bne n2
        lda cellbuf+2
        and #$F8
        ora val
        sta cellbuf+2
        rts
n2      cmp #'P'
        bne n3
        lda val
        asl @
        asl @
        sta t
        lda cellbuf
        and #$C3
        ora t
        sta cellbuf
        rts
n3      ldx #2                  ; $ , % : turn on
b1      cmp onch,x
        jeq on
        dex
        bpl b1
        cmp #'N'
        bne n4
        lda val
        ldx #3
n3b     cmp numch,x
        beq n3c
        dex
        bne n3b
n3c     lda numbits,x
        sta t
        lda cellbuf+1
        and #$3F
        ora t
        sta cellbuf+1
        rts
n4      cmp #'S'
        bne n5
        lda val
        ldx #0
        cmp #'-'
        beq s1
        ldx #2
        cmp #'('
        beq s1
        ldx #3
s1      stx t
        lda cellbuf+1
        and #$FC
        ora t
        sta cellbuf+1
        rts
n5      cmp #'V'
        bne n6
        lda cellbuf+2
        ora #$08
        sta cellbuf+2
        rts
n6      cmp #'O'
        bne n7
        lda cellbuf+3
        ora #$80
        sta cellbuf+3
        rts
n7      cmp #'U'                ; Unformat: turn one thing off
        bne x
        lda val
        cmp #'V'
        bne u1
        lda cellbuf+2
        and #$F7
        sta cellbuf+2
        rts
u1      cmp #'O'
        bne u2
        lda cellbuf+3
        and #$7F
        sta cellbuf+3
        rts
u2      ldx #2
u3      cmp onch,x
        beq off
        dex
        bpl u3
x       rts
on      lda cellbuf+1           ; dollars and percent replace each other;
        and keepmask,x          ; commas go with either
        ora onbits,x
        sta cellbuf+1
        rts
off     lda onbits,x
        eor #$FF
        and cellbuf+1
        sta cellbuf+1
        rts
t       dta 0
.endp
onch    dta c'$,%'
onbits  dta $10, $20, $08
keepmask dta $F7, $FF, $EF      ; $ drops %, % drops $
numch   dta c'.FSE'
numbits dta $00, $40, $80, $C0

; range_go: fmt_one on every cell of the selection (or the cursor's cell)
.proc range_go
        jsr range_of
        lda fr_r1
        sta st_r
rl      lda fr_c1
        sta st_c
cl      jsr cell_get
        bcc have
        jsr empty_rec           ; an empty cell: a record that only holds a format
have    jsr fmt_one
        lda cellbuf+1
        ora #$04                ; individually formatted
        sta cellbuf+1
        jsr cell_put
        bcs full
        lda st_c
        cmp fr_c2
        beq rn
        inc st_c
        bne cl
rn      lda st_r
        cmp fr_r2
        beq done
        inc st_r
        bne rl
done    jmp redraw
full    jsr redraw
        ldx #<s_full
        lda #>s_full
        jmp status_msg
.endp

; global_go: fmt_one on the global format, then on every cell that follows it
.proc global_go
        lda #1
        sta dirty
        ldx #3
g1      lda gfmt,x
        sta cellbuf,x
        dex
        bpl g1
        jsr fmt_one
        ldx #3
g2      lda cellbuf,x
        sta gfmt,x
        dex
        bpl g2
        lda gfmt+1              ; (never marked individual)
        and #$FB
        sta gfmt+1
        lda #0
        sta st_r
rl      lda st_r
        cmp used_r
        bcs done
        lda #0
        sta st_c
cl      lda st_c
        cmp used_c
        bcs rn
        jsr cell_get
        bcs nx
        lda cellbuf+1
        and #$04
        bne nx
        jsr fmt_one
        jsr cell_put
nx      inc st_c
        bne cl
rn      inc st_r
        bne rl
done    jmp redraw
.endp

; empty_rec: cellbuf = an empty cell in the global format
.proc empty_rec
        lda gfmt
        and #$3C
        sta cellbuf
        lda gfmt+1
        sta cellbuf+1
        lda gfmt+2
        sta cellbuf+2
        ldx #6
        lda #0
z       sta cellbuf+3,x
        dex
        bpl z
        rts
.endp

; range_of: fr_c1..fr_c2, fr_r1..fr_r2 = the selection, or the cursor's cell
.proc range_of
        lda sel_on
        beq one
        jsr sel_bounds
        lda c1
        sta fr_c1
        lda c2
        sta fr_c2
        lda r1
        sta fr_r1
        lda r2
        sta fr_r2
        rts
one     lda cur_c
        sta fr_c1
        sta fr_c2
        lda cur_r
        sta fr_r1
        sta fr_r2
        rts
.endp

redraw  inc wchg
        jsr view_draw
        jmp draw_status

; x_wipe: Global > Erase sheet (asks first)
x_wipe
        lda #<s_w1
        sta cq1
        lda #>s_w1
        sta cq1+1
        lda #<s_w2
        sta cq2
        lda #>s_w2
        sta cq2+1
        lda #29
        sta cq1c
        lda #29
        sta cq2c
        jsr confirm_quit
        bcc wx
        jsr store_init
        lda #0
        sta used_c
        sta used_r
        sta by_rows
        sta gfmt+1
        sta gfmt+2
        sta gfmt+3
        sta unk99
        sta lbl_on
        ldx #15
wpc     sta colown,x
        dex
        bpl wpc
        lda #1
        sta auto_on
        lda #$08
        sta gfmt
        lda #DEF_COLW
        sta gwid
        jsr view_init
        lda #0                  ; nothing to lose now
        sta dirty
        inc wchg
        jsr view_draw
        jmp draw_status
wx      rts

; x_width: Command > Width: the selected columns (or the cursor's)
.proc x_width
        ldx cur_c
        lda colw,x
        sta dflt
        lda #<s_cwid
        ldx #>s_cwid
        ldy #MAX_COLW
        jsr ask_num
        bcs x
        beq bad
        sta w
        jsr range_of
        ldx fr_c1
lp      lda w
        sta colw,x
        stx t
        jsr set_own
        ldx t
        cpx fr_c2
        beq done
        inx
        bne lp
done    jmp redraw
bad     jmp e_range
x       rts
w       dta 0
t       dta 0
.endp

; x_gwidth: Global > Width: every column without a width of its own
.proc x_gwidth
        lda gwid
        sta dflt
        lda #<s_gwid
        ldx #>s_gwid
        ldy #MAX_COLW
        jsr ask_num
        bcs x
        beq bad
        sta gwid
        ldx #1
        stx dirty
        ldx #SHEET_COLS-1
lp      txa
        lsr @
        lsr @
        lsr @
        tay
        txa
        and #7
        sta t
        lda colown,y
        ldy t
        and bits,y
        bne own
        lda gwid
        sta colw,x
own     dex
        bpl lp
        jmp redraw
bad     jmp e_range
x       rts
t       dta 0
.endp

; x_goto: Command > Go to
.proc x_goto
        lda #<s_goto
        sta ask_p
        lda #>s_goto
        sta ask_p+1
        lda #0
        sta ilen
        jsr ask
        bcs x
        jsr parse_cell
        bcs bad
        lda rd_col
        sta cur_c
        lda rd_row
        sta cur_r
        lda #0
        sta sel_on
        jmp redraw
bad     ldx #<s_badcell
        lda #>s_badcell
        jmp status_msg
x       rts
.endp

; ask_num: prompt A lo / X hi, highest value Y, offered value dflt
; -> A = the number (Z set if 0), C set = Esc (or not a number: message)
.proc ask_num
        sta ask_p
        stx ask_p+1
        sty top
        lda dflt                ; offer the current value
        sta NUM
        lda #0
        sta NUM+1
        jsr num_dec
        ldx #0
c       lda dbuf,x
        clc
        adc #$20
        sta ibuf,x
        inx
        cpx dlen
        bne c
        stx ilen
        jsr ask
        bcs x
        lda ilen
        beq bad
        lda #0
        sta v
        tax
d       lda ibuf,x
        sec
        sbc #'0'
        cmp #10
        bcs bad
        sta t
        lda v                   ; v = v * 10 + digit
        cmp #26
        bcs bad
        asl @
        asl @
        adc v
        asl @
        adc t
        sta v
        inx
        cpx ilen
        bne d
        lda v
        cmp top
        beq ok
        bcs bad
ok      lda v
        clc
        rts
bad     jsr e_range
        sec
x       rts
v       dta 0
t       dta 0
top     dta 0
.endp

e_range ldx #<s_range
        lda #>s_range
        jmp status_msg

; pick: a box with the line at A lo / X hi; waits for one of the keys listed
; at k_tab+Y (0 ends) -> A = that key (ATASCII, capitals).
; C set = Esc
.proc pick
        sta ask_p
        stx ask_p+1
        sty kp
        lda #12
        sta rx
        lda #9
        sta ry
        lda #56
        sta rw
        lda #4
        sta rh
        jsr rect_save
        lda #ATTR_MENU
        sta CUR_ATTR
        jsr box
        lda #10
        sta CUR_ROW
        lda #14
        sta CUR_COL
        ldx ask_p
        lda ask_p+1
        jsr scr_print
lp      jsr getkey
        cmp #$1C
        beq esc
        jsr key_ascii
        bcs lp
        jsr upper
        sta k
        ldx kp
kk      lda k_tab,x
        beq lp
        cmp k
        beq got
        inx
        bne kk
got     jsr rect_restore
        lda k
        clc
        rts
esc     jsr rect_restore
        sec
        rts
k       dta 0
kp      dta 0
.endp

op      dta 0
val     dta 0
dflt    dta 0
fr_c1   dta 0
fr_c2   dta 0
fr_r1   dta 0
fr_r2   dta 0

k_tab
k_just  dta c'LCR',0
k_numt  dta c'.FSE',0
k_sign  dta c'-(D',0
k_prot  dta c'VO',0
k_unf   dta c'$,%VO',0
k_gopt  dta c'JMP$,%NSVO',0

s_just  dta d'Justify:  ',$FE,d'L Left   ',$FE,d'C Centre   ',$FE,d'R Right',$FF
s_numt  dta d'Number:  ',$FE,d'. Fixed  ',$FE,d'F Floating  ',$FE,d'S Scientific  ',$FE,d'E Eng.',$FF
s_sign  dta d'Sign:  ',$FE,d'- Minus   ',$FE,d'( Parentheses   ',$FE,d'D DR/CR',$FF
s_protq  dta d'Protect:  ',$FE,d'V Value   ',$FE,d'O Entry',$FF
s_unf   dta d'Unformat: ',$FE,d'$ Dollars ',$FE,d', Commas ',$FE,d'% Pct ',$FE,d'V Value ',$FE,d'O Entry',$FF
s_gopt  dta d'Global: ',$FE,d'J ',$FE,d'M ',$FE,d'P ',$FE,d'$ ',$FE,d', ',$FE,d'% ',$FE,d'N(umber) ',$FE,d'S(ign) ',$FE,d'V ',$FE,d'O',$FF
s_marg  dta d'Margin (0-7):',$FF
s_prec  dta d'Precision (0-10):',$FF
s_cwid dta d'Column width (1-36):',$FF
s_gwid  dta d'Global column width (1-36):',$FF
s_goto  dta d'Go to which cell?',$FF
s_range dta d'Out of range',$FF
s_w1    dta d'Erase the whole sheet?',$FF
s_w2    dta d'This cannot be undone.',$FF
