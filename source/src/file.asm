; ---------------------------------------------------------------------------
; file.asm - SynCalc files (milestone 6): File > Load, File > Save,
; Global > Erase sheet. Assembled at $9000, above the MEMAC window, and kept
; below $9C00 (the OS screen sits at $9C20 when BASIC is enabled).
;
; A worksheet is a 154-byte header, then every cell of the rectangle A1 to
; the last row and column, bottom-right cell first. Labels that spill into
; empty cells are saved with copies of the spilled text in those cells
; (continuation cells); loading removes them again and saving recreates them.
; NOT, which SynCalc lacks, is rewritten out of @IF conditions when saving.
; ---------------------------------------------------------------------------

ICSTA      = $0343
CIO_GETCHR = $07
IOBUF      = savebuf            ; 255-byte disk buffer (no dialog is up then)
HDR        = savebuf+256        ; 154-byte header
CM_OWN     = savebuf+512        ; per column: owner of the spilled text, $FF none
CM_POS     = savebuf+640        ; per column: where in the owner's text
HDR_LEN    = 154
H_GFMT     = $94
obuf       = ebuf               ; NOT rewriting output (not editing then)

; --- CIO on channel 1 --------------------------------------------------------
.proc cio1                      ; A = command -> Y status, N set = error
        ldx #$10
        sta ICCOM,x
        jsr io_off              ; no mouse interrupts or VBXE window meanwhile
        ldx #$10
        jsr CIOV
        sty st
        jsr io_on
        ldy st                  ; (N from the status again)
        rts
st      dta 0
.endp

.proc f_open                    ; A = 4 read, 8 write; fname
        pha
        lda #CIO_CLOSE
        jsr cio1
        ldx #$10
        pla
        sta ICAX1,x
        lda #0
        sta ICAX2,x
        sta io_err
        sta rd_pos
        sta rd_len
        sta rd_end
        sta wr_len
        lda #<fname
        sta ICBAL,x
        lda #>fname
        sta ICBAH,x
        lda #CIO_OPEN
        jmp cio1
.endp

f_close lda #CIO_CLOSE
        jmp cio1

.proc io_buf                    ; channel 1 buffer = IOBUF, length A
        ldx #$10
        sta ICBLL,x
        lda #0
        sta ICBLH,x
        lda #<IOBUF
        sta ICBAL,x
        lda #>IOBUF
        sta ICBAH,x
        rts
.endp

; rd_byte: next byte of the file -> A. C set = no more
.proc rd_byte
        ldx rd_pos
        cpx rd_len
        bcc have
        lda rd_end
        bne eof
        lda #255
        jsr io_buf
        lda #CIO_GETCHR
        jsr cio1
        cpy #1
        beq got
        inc rd_end
        cpy #136                ; end of file: what came is good
        beq got
        sty io_err
        lda #0
        sta rd_len
        beq eof
got     ldx #$10
        lda ICBLL,x
        sta rd_len
        ldx #0
        stx rd_pos
        cpx rd_len
        bcs eof
have    lda IOBUF,x
        inc rd_pos
        clc
        rts
eof     sec
        rts
.endp

; wr_byte: A to the file (buffered); wr_flush writes the buffer out
.proc wr_byte
        ldx wr_len
        sta IOBUF,x
        inx
        stx wr_len
        cpx #255
        beq wr_flush
        rts
.endp
.proc wr_flush
        lda wr_len
        beq x
        jsr io_buf
        lda #0
        sta wr_len
        lda #CIO_PUTCHR
        jsr cio1
        bpl x
        sty io_err
x       rts
.endp

; =============================================================================
; load_file: fname at (lt_c, lt_r). At A1 the header's settings (widths,
; global format, recalc order and mode) are taken too.
.proc load_file
        lda used_c              ; loaded into an empty sheet: nothing unsaved
        ora used_r
        sta ld_was
        lda #4
        jsr f_open
        bpl ok
        jmp f_fail
ok      ldx #0
h       stx t
        jsr rd_byte
        jcs short
        ldx t
        sta HDR,x
        inx
        cpx #HDR_LEN
        bne h
        lda HDR+1
        jmi bad
        lda HDR
        cmp #SHEET_ROWN
        jcs bad
        lda lt_c
        ora lt_r
        bne cells
        jsr apply_hdr
cells   lda HDR
        sta ld_r
        lda HDR+1
        sta ld_c
        lda #0
        sta ld_lost
cl      ldx #0                  ; flag, f1, f2, length
c4      stx t
        jsr rd_byte
        jcs short
        ldx t
        sta cellbuf,x
        inx
        cpx #4
        bne c4
        lda cellbuf+3
        and #$7F
        sta n
        ldx #0
pl      cpx n
        beq pd
        stx t
        jsr rd_byte
        jcs short
        ldx t
        sta cellbuf+REC_HDR,x
        inx
        bne pl
pd      ldx #5                  ; values are not in the file
        lda #0
z       sta cellbuf+4,x
        dex
        bpl z
        jsr num_val
        jsr ld_keep
        bcs nx
        lda ld_c
        clc
        adc lt_c
        bcs lost
        cmp #SHEET_COLS
        bcs lost
        sta st_c
        lda ld_r
        clc
        adc lt_r
        bcs lost
        cmp #SHEET_ROWN
        bcs lost
        sta st_r
        jsr shift_abs
        jsr cell_put
        bcs full
        jmp nx
lost    inc ld_lost
nx      lda ld_c
        beq nr
        dec ld_c
        jmp cl
nr      lda ld_r
        beq done
        dec ld_r
        lda HDR+1
        sta ld_c
        jmp cl
done    jsr f_close
        ldx #<s_working         ; read: now the sheet is put together (as
        lda #>s_working         ; SynCalc: Loading, then Working)
        jsr with_note
        jsr ld_tidy
        ldx #<s_loaded
        lda #>s_loaded
        ldy ld_lost
        beq fin
        ldx #<s_lost
        lda #>s_lost
fin     stx t2
        sta t2+1
        jsr after
        lda ld_was              ; (after the tidying and recalculating)
        sta dirty
        ldx t2
        lda t2+1
        jmp with_name
short   lda io_err
        beq sh2
        jsr f_close
        jsr ld_tidy
        jsr after
        jmp f_fail2
sh2     ldx #<s_short
        lda #>s_short
        bne end
bad     ldx #<s_notsc
        lda #>s_notsc
        bne end
full    ldx #<s_full
        lda #>s_full
end     stx t2
        sta t2+1
        jsr f_close
        jsr ld_tidy
        jsr after
        ldx t2
        lda t2+1
        jmp status_msg
n       dta 0
t       dta 0
t2      dta a(0)
.endp

; after: recalculate and show the sheet after a load
.proc after
        jsr recalc              ; twice: formulas that refer ahead in the
        jsr recalc              ; order get their values too (SynCalc shows 0)
        jsr view_draw
        jmp draw_status
.endp

; num_val: a plain number (00 + BCD, or 19 00 + BCD) gets its value now,
; as recalc leaves plain numbers alone
.proc num_val
        lda cellbuf
        and #$C0
        cmp #$80
        bne x
        ldy #1
        lda cellbuf+3
        and #$7F
        cmp #7
        beq pos
        cmp #8
        bne x
        lda cellbuf+REC_HDR
        cmp #TK_NEG
        bne x
        iny
pos     lda cellbuf+REC_HDR-1,y
        bne x                   ; not a number token
        sty t
        ldx #0
c       lda cellbuf+REC_HDR,y
        sta cellbuf+4,x
        iny
        inx
        cpx #6
        bne c
        lda t
        cmp #2
        bne x
        lda cellbuf+4
        beq x
        eor #$80
        sta cellbuf+4
x       rts
t       dta 0
.endp

; ld_keep: C set = do not store this cell (an empty cell in the global format)
.proc ld_keep
        lda cellbuf
        and #$C0
        bne keep
        lda HDR+H_GFMT
        and #$3F
        cmp cellbuf
        bne keep
        lda HDR+H_GFMT+1
        cmp cellbuf+1
        bne keep
        lda HDR+H_GFMT+2
        cmp cellbuf+2
        bne keep
        lda cellbuf+3
        bne keep
        sec
        rts
keep    clc
        rts
.endp

; shift_abs: loading away from A1 moves [absolute] references with the sheet
.proc shift_abs
        lda lt_c
        ora lt_r
        beq x
        lda cellbuf
        and #$C0
        cmp #$80
        bne x
        lda cellbuf+3
        and #$7F
        sta n
        ldx #0
lp      cpx n
        bcs x
        lda cellbuf+REC_HDR,x
        bne n1
        txa                     ; number: 7 bytes
        clc
        adc #7
        tax
        bne lp
n1      cmp #TK_REL
        beq r3
        cmp #TK_ABS
        bne one
        lda cellbuf+REC_HDR+1,x
        clc
        adc lt_r
        bcc a1
        lda #$FF                ; off the sheet: shows ???
a1      sta cellbuf+REC_HDR+1,x
        lda cellbuf+REC_HDR+2,x
        clc
        adc lt_c
        bcc a2
        lda #$FF
a2      sta cellbuf+REC_HDR+2,x
r3      inx
        inx
one     inx
        bne lp
x       rts
n       dta 0
.endp

; apply_hdr: the header's settings become the sheet's
.proc apply_hdr
        ldy #0
        lda HDR+2
        beq o
        iny
o       sty by_rows
        ldy #1
        lda HDR+3
        beq m
        dey
m       sty auto_on
        ldx #SHEET_COLS-1
w       lda HDR+4,x
        bne w1
        lda #1
w1      cmp #MAX_COLW+1
        bcc w2
        lda #MAX_COLW
w2      sta colw,x
        dex
        bpl w
        ldx #15
b       lda HDR+$84,x
        sta colown,x
        dex
        bpl b
        ldx #3
g       lda HDR+H_GFMT,x
        sta gfmt,x
        dex
        bpl g
        lda HDR+$98
        sta gwid
        lda HDR+$99
        sta unk99
        inc wchg
        rts
.endp

; ld_tidy: remove the continuation cells of labels that spill over, over the
; loaded rectangle
.proc ld_tidy
        lda HDR+1               ; end column (exclusive), capped
        clc
        adc lt_c
        bcs c1
        adc #1
        bcs c1
        cmp #SHEET_COLS+1
        bcc c2
c1      lda #SHEET_COLS
c2      sta ce
        lda HDR
        clc
        adc lt_r
        bcs r1
        adc #1
        bcc r2
r1      lda #SHEET_ROWN
r2      sta re
        lda lt_r
        sta tr
row     lda lt_c
        sta tc
col     lda tc
        cmp ce
        jcs nrow
        sta st_c
        lda tr
        sta st_r
        jsr spill_src           ; an overflowing label here? (copies it to ebuf)
        bcs nxc
        ldx tc
cc      inx
        cpx #SHEET_COLS
        bcs nxc
        lda pos
        cmp olen
        bcs nxc
        stx ccol
        stx st_c
        lda tr
        sta st_r
        jsr cell_get
        bcs nxc
        lda cellbuf             ; same format bytes as the owner
        cmp o0
        bne nxc
        lda cellbuf+1
        cmp o1
        bne nxc
        lda cellbuf+2
        cmp o2
        bne nxc
        lda cellbuf+3
        eor o3
        and #$80
        bne nxc
        jsr slice_n
        lda cellbuf+3
        and #$7F
        cmp sl_n
        bne nxc
        ldy #0                  ; and the text that would spill there
        ldx pos
tx      cpy sl_n
        beq same
        lda cellbuf+REC_HDR,y
        cmp ebuf,x
        bne nxc
        iny
        inx
        bne tx
same    jsr cell_erase
        ldx ccol
        lda pos
        clc
        adc colw,x
        sta pos
        jmp cc
nxc     inc tc
        jmp col
nrow    inc tr
        lda tr
        cmp re
        jcc row
        rts
ce      dta 0
re      dta 0
tr      dta 0
tc      dta 0
.endp

; spill_src: (st_c, st_r) a label longer than its column? C clear = yes:
; o0..o3 = its format bytes, its text in ebuf, olen, pos = its column width
.proc spill_src
        jsr cell_get
        bcs no
        lda cellbuf
        and #$C0
        cmp #$40
        bne no
        lda cellbuf+2           ; only labels marked to overflow spill
        and #$10
        beq no
        ldx st_c
        lda cellbuf+3
        and #$7F
        sta olen
        cmp colw,x
        beq no
        bcc no
        lda colw,x
        sta pos
        ldx #3
o       lda cellbuf,x
        sta o0,x
        dex
        bpl o
        ldx olen
t       dex
        bmi y
        lda cellbuf+REC_HDR,x
        sta ebuf,x
        jmp t
y       clc
        rts
no      sec
        rts
.endp

; slice_n: sl_n = min(width of column ccol, olen - pos)
.proc slice_n
        lda olen
        sec
        sbc pos
        ldx ccol
        cmp colw,x
        bcc s
        lda colw,x
s       sta sl_n
        rts
.endp

; =============================================================================
; save_file: the whole sheet to fname, in SynCalc's format
.proc save_file
        jsr sv_size
        lda #8
        jsr f_open
        bpl ok
        jmp f_fail
ok      lda sv_lr               ; header
        jsr wr_byte
        lda sv_lc
        jsr wr_byte
        lda by_rows
        beq o
        lda #$FF
o       jsr wr_byte
        lda auto_on
        eor #1
        beq m
        lda #$FF
m       jsr wr_byte
        ldx #0
w       stx t
        lda colw,x
        jsr wr_byte
        ldx t
        inx
        bpl w
        ldx #0
b       stx t
        lda colown,x
        jsr wr_byte
        ldx t
        inx
        cpx #16
        bne b
        ldx #0
g       stx t
        lda gfmt,x
        jsr wr_byte
        ldx t
        inx
        cpx #4
        bne g
        lda gwid
        jsr wr_byte
        lda unk99
        jsr wr_byte
        lda sv_lr
        sta sv_r
row     lda sv_r
        jsr row_map
        lda sv_lc
        sta sv_c
col     ldx sv_c
        lda CM_OWN,x
        cmp #$FF
        beq own
        sta st_c                ; a continuation: a slice of the owner's text
        lda sv_r
        sta st_r
        jsr spill_src
        ldx sv_c
        lda CM_POS,x
        sta pos
        stx ccol
        jsr slice_n
        lda o0
        jsr wr_byte
        lda o1
        jsr wr_byte
        lda o2
        jsr wr_byte
        lda o3
        and #$80
        ora sl_n
        jsr wr_byte
        ldx pos
        stx t
s1      lda sl_n
        beq next
        dec sl_n
        ldx t
        lda ebuf,x
        inc t
        jsr wr_byte
        jmp s1
own     lda sv_c
        sta st_c
        lda sv_r
        sta st_r
        jsr cell_get
        bcc have
        lda gfmt                ; an empty cell, in the global format
        and #$3F
        jsr wr_byte
        lda gfmt+1
        jsr wr_byte
        lda gfmt+2
        jsr wr_byte
        lda #0
        jsr wr_byte
        jmp next
have    jsr sv_cell
next    lda sv_c
        beq nrow
        dec sv_c
        jmp col
nrow    lda sv_r
        beq fin
        dec sv_r
        jmp row
fin     jsr wr_flush
        jsr f_close
        lda io_err
        beq good
        jmp f_fail2
good    lda #0                  ; saved: nothing unsaved now
        sta dirty
        ldx #<s_saved
        lda #>s_saved
        jmp with_name
t       dta 0
.endp

; sv_cell: write the cell in cellbuf (st_c, st_r)
.proc sv_cell
        lda cellbuf+3
        and #$7F
        sta n
        lda cellbuf
        and #$C0
        cmp #$80
        bne out
        ldx n                   ; a formula: NOT rewritten out
        stx tlen
c       dex
        bmi c2
        lda cellbuf+REC_HDR,x
        sta tbuf,x
        jmp c
c2      lda st_c
        sta ev_c
        lda st_r
        sta ev_r
        jsr not_out
        bcs out                 ; (could not: saved as it is)
        lda tlen
        sta n
        ldx n
c3      dex
        bmi c4
        lda tbuf,x
        sta cellbuf+REC_HDR,x
        jmp c3
c4      lda cellbuf+3
        and #$80
        ora n
        sta cellbuf+3
out     ldx #0
o4      stx t
        lda cellbuf,x
        jsr wr_byte
        ldx t
        inx
        cpx #4
        bne o4
        ldx #0
op      cpx n
        beq x
        stx t
        lda cellbuf+REC_HDR,x
        jsr wr_byte
        ldx t
        inx
        bne op
x       rts
n       dta 0
t       dta 0
.endp

; sv_size: sv_lr, sv_lc = the last row and column with anything to save
.proc sv_size
        lda #0
        sta sv_lr
        sta sv_lc
        sta sv_r
r       lda sv_r
        cmp used_r
        bcs x
        jsr row_map
        lda rm_any
        beq n
        lda sv_r
        sta sv_lr
        lda rm_max
        cmp sv_lc
        bcc n
        sta sv_lc
n       inc sv_r
        bne r
x       rts
.endp

; row_map: row A -> CM_OWN / CM_POS for the columns that spilled text
; fills; rm_any = anything in the row, rm_max = last column used or filled
.proc row_map
        sta rm_r
        ldx #SHEET_COLS-1
        lda #$FF
cl      sta CM_OWN,x
        dex
        bpl cl
        lda #0
        sta rm_any
        sta rm_max
        sta rm_c
lp      lda rm_c
        cmp used_c
        bcs x
        sta st_c
        lda rm_r
        sta st_r
        jsr cell_exists
        beq nx
        lda #1
        sta rm_any
        lda rm_c
        cmp rm_max
        bcc m1
        sta rm_max
m1      jsr spill_src
        bcs nx
        ldx rm_c
cc      inx
        cpx #SHEET_COLS
        bcs nx
        lda pos
        cmp olen
        bcs nx
        stx ccol
        stx st_c
        lda rm_r
        sta st_r
        jsr cell_exists
        bne nx
        ldx ccol
        lda rm_c
        sta CM_OWN,x
        lda pos                 ; (the sheet's size counts real cells only:
        sta CM_POS,x            ; SynCalc cuts the spill at the last column)
        clc
        adc colw,x
        sta pos
        jmp cc
nx      inc rm_c
        jmp lp
x       rts
rm_r    dta 0
rm_c    dta 0
.endp

; =============================================================================
; not_out: rewrite NOT out of the @IF conditions in tbuf/tlen (cell ev_c, ev_r):
; NOT a<b -> a>=b, NOT (x AND y) -> NOT x OR NOT y and so on.
; C set = could not (then the formula is saved as it is).
.proc not_out
        lda #8
        sta np
again   jsr has_not
        bcc ok
        dec np
        beq fail
        ldx tlen
        lda #TK_END
        sta tbuf,x
        lda #0
        sta tp
        sta olen
        sta vsp
        sta ev_err
        lda #1
        sta ev_skip             ; expressions are read, never worked out
        jsr rw_run
        lda ev_err
        bne fail
        ldx olen
        stx tlen
c       dex
        bmi again
        lda obuf,x
        sta tbuf,x
        jmp c
ok      clc
        rts
fail    sec
        rts
np      dta 0
.endp

rw_run  tsx                     ; errors come back here (as in evaluate)
        stx ev_sp
        jmp rw_main

; has_not: C set = tbuf holds a NOT
.proc has_not
        ldx #0
lp      cpx tlen
        bcs no
        lda tbuf,x
        cmp #TK_NOT
        beq yes
        ldy #7
        cmp #TK_NUM
        beq sk
        ldy #3
        cmp #TK_REL
        beq sk
        cmp #TK_ABS
        beq sk
        ldy #1
sk      inx
        dey
        bne sk
        beq lp
yes     sec
        rts
no      clc
        rts
.endp

; rw_main: copy tokens, rewriting each @IF condition
.proc rw_main
lp      ldx tp
        lda tbuf,x
        cmp #TK_END
        beq x
        cmp #TK_IF
        beq fif
        ldy #7
        cmp #TK_NUM
        beq cp
        ldy #3
        cmp #TK_REL
        beq cp
        cmp #TK_ABS
        beq cp
        ldy #1
cp      sty n
c1      jsr emit_tp
        dec n
        bne c1
        beq lp
fif     jsr emit_tp
        lda #0
        jsr rw_or
        jmp lp
x       rts
n       dta 0
.endp

emit_tp ldx tp
        lda tbuf,x
        inc tp
.proc oput
        ldx olen
        cpx #127
        bcs e
        sta obuf,x
        inc olen
        rts
e       jmp ev_calc
.endp

; rw_or: A = 1 if negated. Negated, the ORs become ANDs (De Morgan)
.proc rw_or
        pha
        jsr rw_andw
lp      ldx tp
        lda tbuf,x
        cmp #TK_OR
        bne x
        inc tp
        pla
        pha
        beq o
        lda #TK_AND
        bne e
o       lda #TK_OR
e       jsr oput
        pla
        pha
        jsr rw_andw
        jmp lp
x       pla
        rts
.endp

; rw_andw: an AND chain; negated with two or more parts it becomes an OR
; chain, which goes in parentheses (AND binds tighter)
.proc rw_andw
        pha
        lda olen
        pha
        tsx
        lda $0102,x
        jsr rw_and
        sta t
        pla
        sta st0
        pla
        beq x
        lda t
        cmp #2
        bcc x
        ldx olen
        cpx #126
        bcs e
sh      cpx st0
        beq ins
        lda obuf-1,x
        sta obuf,x
        dex
        jmp sh
ins     lda #TK_LP
        sta obuf,x
        inc olen
        lda #TK_RP
        jmp oput
x       rts
e       jmp ev_calc
t       dta 0
st0     dta 0
.endp

; rw_and: A = negated -> A = number of parts
.proc rw_and
        pha                     ; negated
        lda #1
        pha                     ; parts
        tsx
        lda $0102,x
        jsr rw_not
lp      ldx tp
        lda tbuf,x
        cmp #TK_AND
        bne x
        inc tp
        tsx
        lda $0102,x
        beq a
        lda #TK_OR
        bne e
a       lda #TK_AND
e       jsr oput
        tsx
        inc $0101,x
        lda $0102,x
        jsr rw_not
        jmp lp
x       pla
        tay
        pla
        tya
        rts
.endp

.proc rw_not
        tay
        ldx tp
        lda tbuf,x
        cmp #TK_NOT
        bne p
        inc tp
        tya
        eor #1
        jmp rw_not
p       tya
        jmp rw_prim
.endp

; rw_prim: ( condition ) or a comparison, negated if A = 1
.proc rw_prim
        tsx
        cpx #$60
        bcs ok
        jmp ev_calc
ok      pha
        ldx tp
        lda tbuf,x
        cmp #TK_LP
        bne rel
        jsr is_cond
        bcc rel
        pla
        pha
        bne ng
        jsr emit_tp             ; ( kept
        pla
        pha
        jsr rw_or
        ldx tp
        lda tbuf,x
        cmp #TK_RP
        bne syn
        jsr emit_tp
        pla
        rts
ng      inc tp                  ; negated: the result is an AND chain (any OR
        pla                     ; parts in it get parentheses), safe as it is
        pha
        jsr rw_or
        ldx tp
        lda tbuf,x
        cmp #TK_RP
        bne syn
        inc tp
        pla
        rts
rel     jsr cp_expr
        ldx tp
        lda tbuf,x
        cmp #TK_EQ
        bcc syn
        cmp #TK_GT+1
        bcs syn
        inc tp
        tay
        pla
        beq keep
        lda flip-TK_EQ,y
        jmp put
keep    tya
put     jsr oput
        jmp cp_expr
syn     jmp ev_syntax
.endp
;            =       <>      <=      >=      <       >
flip    dta TK_NE, TK_EQ, TK_GT, TK_LT, TK_GE, TK_LE

; cp_expr: copy one expression as it is (read with the evaluator)
.proc cp_expr
        lda tp
        pha
        jsr ev_add
        pla
        sta cx
c       ldx cx
        cpx tp
        beq x
        lda tbuf,x
        inc cx
        jsr oput
        jmp c
x       rts
cx      dta 0
.endp

; =============================================================================
; File > Load, File > Save, Global > Erase sheet

x_load
        lda #<s_askat           ; where: A1 unless changed
        sta ask_p
        lda #>s_askat
        sta ask_p+1
        lda #'A'
        sta ibuf
        lda #'1'
        sta ibuf+1
        lda #2
        sta ilen
        jsr ask
        bcs ax
        jsr parse_cell
        bcs badc
        lda rd_col
        sta lt_c
        lda rd_row
        sta lt_r
        ldx #<s_loading
        lda #>s_loading
        jsr with_note
        jmp load_file
badc    ldx #<s_badcell
        lda #>s_badcell
        jmp status_msg
ax      rts

x_save
        ldx #<s_saving
        lda #>s_saving
        jsr with_note
        jmp save_file




; --- error handling used only here ---------------------------------------
; f_fail: a CIO error (status in Y) -> red message; the file is closed
f_fail  sty io_err
f_fail2 jsr f_close
        lda io_err
        ldx #<s_nofile
        ldy #>s_nofile
        cmp #170
        beq ff
        ldx #<s_dfull
        ldy #>s_dfull
        cmp #162
        beq ff
        sta NUM                 ; "Disk error nnn"
        lda #0
        sta NUM+1
        jsr num_dec
        ldx #0
fe      lda s_derr,x
        sta msgbuf,x
        inx
        cmp #$FF
        bne fe
        dex
        ldy #0
fd      lda dbuf,y
        sta msgbuf,x
        inx
        iny
        cpy dlen
        bne fd
        lda #$FF
        sta msgbuf,x
        ldx #<msgbuf
        ldy #>msgbuf
ff      tya
        jmp status_msg


; --- working state (only while loading or saving) -----------------------
msgbuf  .ds 24
io_err  dta 0
rd_pos  dta 0
rd_len  dta 0
rd_end  dta 0
wr_len  dta 0
lt_c    dta 0                   ; where a load goes
lt_r    dta 0
ld_c    dta 0
ld_r    dta 0
ld_lost dta 0
ld_was  dta 0
sv_lr   dta 0
sv_lc   dta 0
sv_r    dta 0
sv_c    dta 0
rm_any  dta 0
rm_max  dta 0
o0      dta 0                   ; o0..o3: the spilling label's format bytes
o1      dta 0
o2      dta 0
o3      dta 0
olen    dta 0
pos     dta 0
ccol    dta 0
sl_n    dta 0

s_askat dta d'Put its A1 at which cell?',$FF
s_loading dta d'Loading ',$FF
s_working dta d'Working... ',$FF
s_saving dta d'Saving ',$FF
s_loaded dta d'Loaded ',$FF
s_saved dta d'Saved ',$FF
s_lost  dta d'Cells off the sheet: ',$FF
s_short dta d'The file ends too soon',$FF
s_notsc dta d'Not a SynCalc file',$FF
s_nofile dta d'File not found',$FF
s_dfull dta d'Disk full',$FF
s_derr  dta d'Disk error ',$FF

