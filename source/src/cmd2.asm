; ---------------------------------------------------------------------------
; cmd2.asm - overlay OV_CMD2 (milestone 7 step 2): Edit > Copy, Move,
; Insert and Delete, as SynCalc 1985's manual describes them:
;
; Copy source destination: the source (a cell, or a row or column segment,
;   or a block) is copied, contents and formats, to every cell of the
;   destination as its top-left corner. Tokens are copied as they are, so
;   relative references stay relative and [absolute] ones absolute.
; Move source targetcell: the block moves; "no cell references are changed"
;   (the tokens move as they are). What was under the target is replaced,
;   and the source cells left behind are cleared.
; Insert / Delete a row or column: the cells after it move, and every
;   reference in every formula is adjusted (both ends of a range on their
;   own), so @SUM(B7:B18) becomes @SUM(B7:B19) after inserting row 8.
;   A reference to a deleted row or column is kept pointing off the sheet,
;   and the formula shows ??? (SynCalc does the same).
; ---------------------------------------------------------------------------

ROWBUF  = savebuf               ; one index row (256 bytes)
OWNB    = savebuf+256           ; colown, one byte per column (128)

; ===========================================================================
; x_copy: Edit > Copy
.proc x_copy
        jsr sel_txt             ; source: the selection or the cursor's cell
        lda #<s_cfrom
        ldx #>s_cfrom
        jsr ask_rng
        bcs x
        jsr keep_src
        lda #0                  ; destination: the cursor's cell to start with
        sta ilen
        jsr cur_txt
        lda #<s_cto
        ldx #>s_cto
        jsr ask_rng
        bcs x
        lda pr_r1               ; each destination cell gets the source block
        sta dr
dl      lda pr_c1
        sta dc
dc_l    jsr paste
        lda dc
        cmp pr_c2
        beq dn
        inc dc
        bne dc_l
dn      lda dr
        cmp pr_r2
        beq done
        inc dr
        bne dl
done    jmp finish
x       rts
.endp

; x_move: Edit > Move
.proc x_move
        jsr sel_txt
        lda #<s_mfrom
        ldx #>s_mfrom
        jsr ask_rng
        bcs x
        jsr keep_src
        lda #0
        sta ilen
        jsr cur_txt
        lda #<s_mto
        ldx #>s_mto
        jsr ask_rng
        bcs x
        lda pr_c1
        sta dc
        lda pr_r1
        sta dr
        jsr paste
        lda sr1                 ; clear what is left of the source
        sta st_r
rl      lda sc1
        sta st_c
cl      jsr in_dest
        bcc keep
        jsr cell_erase
keep    lda st_c
        cmp sc2
        beq rn
        inc st_c
        bne cl
rn      lda st_r
        cmp sr2
        beq done
        inc st_r
        bne rl
done    jmp finish
x       rts
.endp

; in_dest: (st_c, st_r) inside the block pasted at (dc, dr)? C clear = yes
.proc in_dest
        lda st_c
        sec
        sbc dc
        bcc no
        cmp wdt
        bcs no
        lda st_r
        sec
        sbc dr
        bcc no
        cmp hgt
        bcs no
        clc
        rts
no      sec
        rts
.endp

; keep_src: the range just read is the source: sc1..sc2, sr1..sr2, wdt, hgt
.proc keep_src
        lda pr_c1
        sta sc1
        lda pr_c2
        sta sc2
        sec
        sbc sc1
        clc
        adc #1
        sta wdt
        lda pr_r1
        sta sr1
        lda pr_r2
        sta sr2
        sec
        sbc sr1
        clc
        adc #1
        sta hgt
        rts
.endp

; paste: copy the source block so its top-left lands on (dc, dr). Copies
; run backwards when the target is after the source, so an overlap is safe.
.proc paste
        lda dr
        cmp sr1
        bne d
        lda dc
        cmp sc1
d       jeq x                   ; onto itself: nothing to do
        bcs back
        lda #0                  ; forwards
        sta i
        sta j
        lda #1
        sta stp
        bne go
back    lda hgt
        sec
        sbc #1
        sta i
        lda wdt
        sec
        sbc #1
        sta j
        lda #$FF
        sta stp
go      lda wdt
        sec
        sbc #1
        sta jlast
        lda j
        sta j0
lp      lda dc                  ; target (dc + j, dr + i): on the sheet?
        clc
        adc j
        bcs nx
        cmp #SHEET_COLS
        bcs nx
        sta tc
        lda dr
        clc
        adc i
        bcs nx
        cmp #SHEET_ROWN
        bcs nx
        sta tr
        lda sc1
        clc
        adc j
        sta st_c
        lda sr1
        clc
        adc i
        sta st_r
        jsr cell_get
        lda tc
        sta st_c
        lda tr
        sta st_r
        bcs empty
        jsr cell_put
        jmp nx
empty   jsr cell_erase
nx      lda stp                 ; next j, then next i
        bmi bj
        lda j
        cmp jlast
        beq ni
        inc j
        bne lp
ni      lda #0
        sta j
        lda i
        clc
        adc #1
        cmp hgt
        beq x
        sta i
        jmp lp
bj      lda j
        beq bi
        dec j
        jmp lp
bi      lda jlast
        sta j
        lda i
        beq x
        dec i
        jmp lp
x       rts
i       dta 0
j       dta 0
j0      dta 0
jlast   dta 0
stp     dta 0
tc      dta 0
tr      dta 0
.endp

; ===========================================================================
; x_insert / x_delete: Edit > Insert, Edit > Delete
.proc x_insert
        lda #0
        beq both
.endp
.proc x_delete
        lda #2
.endp
.proc both
        sta mode
        lda #<s_rowcol
        ldx #>s_rowcol
        ldy #k_rc-k_tab2
        jsr pick2
        bcs x
        cmp #'R'
        beq row
        inc mode                ; column: mode 1 (insert) or 3 (delete)
        lda cur_c               ; offer the cursor's column
        jsr col_txt0
        lda #<s_atcol
        ldx #>s_atcol
        jsr ask_col
        bcs x
        jmp go
row     lda cur_r
        jsr row_txt0
        lda #<s_atrow
        ldx #>s_atrow
        jsr ask_row
        bcs x
go      sta at
        jsr adj_refs            ; every formula, before anything moves
        lda mode
        and #1
        bne cols
        jsr shift_rows
        jmp finish
cols    jsr shift_cols
        jmp finish
x       rts
.endp

; finish: recalculate (if automatic) and show the sheet again
finish  jsr recalc_auto
        inc wchg
        jsr view_draw
        jmp draw_status

; rmap: position A (a row: modes 0, 2; a column: modes 1, 3) after the change.
; Off the sheet stays off the sheet; a deleted one becomes $FF (off).
.proc rmap
        ldx mode
        cpx #2
        bcs del
        cmp lim                 ; insert: at or after it moves on one
        bcs x
        cmp at
        bcc x
        adc #0                  ; (C is set)
x       rts
del     cmp lim
        bcs x
        cmp at
        bcc x
        bne dn
        lda #$FF                ; the deleted row or column
        rts
dn      sbc #1                  ; (C is set)
        rts
.endp

; adj_refs: every reference in every formula follows the change
.proc adj_refs
        lda #SHEET_ROWN         ; lim: first value off the sheet
        ldx mode
        cpx #1
        beq c
        cpx #3
        bne r
c       lda #SHEET_COLS
r       sta lim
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
        lda cellbuf
        and #$C0
        cmp #$80
        bne nx
        jsr adj_cell
        bcc nx
        jsr cell_put            ; (same size: it fits where it was)
nx      inc st_c
        bne cl
rn      inc st_r
        bne rl
done    rts
.endp

; adj_cell: the tokens of the formula in cellbuf at (st_c, st_r).
; C set = something changed
.proc adj_cell
        lda #0
        sta chg
        lda st_c                ; the cell's own new place
        sta oc
        lda st_r
        sta orow
        jsr own_new
        lda cellbuf+3
        and #$7F
        sta n
        ldx #0
lp      cpx n
        bcs x
        lda cellbuf+REC_HDR,x
        bne n1
        txa                     ; a number: skip it
        clc
        adc #7
        tax
        bne lp
n1      cmp #TK_REL
        bne n2
        stx p
        jsr relr
        ldx p
        inx
        inx
        inx
        bne lp
n2      cmp #TK_ABS
        bne n3
        stx p
        jsr absr
        ldx p
        inx
        inx
        inx
        bne lp
n3      inx
        bne lp
x       lda chg
        cmp #1
        rts
n       dta 0
p       dta 0
.endp

; own_new: nc, nr = where the cell (oc, orow) will be
.proc own_new
        lda oc
        sta nc
        lda orow
        sta nr
        lda mode
        and #1
        bne c
        lda orow
        jsr rmap
        sta nr
        rts
c       lda oc
        jsr rmap
        sta nc
        rts
.endp

; rel: the relative reference at cellbuf+REC_HDR+p
.proc relr
        ldx adj_cell.p
        lda mode
        and #1
        bne c
        lda orow                ; rows: target = own row + offset
        clc
        adc cellbuf+REC_HDR+1,x
        jsr rmap
        sec
        sbc nr
        ldx adj_cell.p
        cmp cellbuf+REC_HDR+1,x
        beq x
        sta cellbuf+REC_HDR+1,x
        inc chg
x       rts
c       lda oc
        clc
        adc cellbuf+REC_HDR+2,x
        jsr rmap
        sec
        sbc nc
        ldx adj_cell.p
        cmp cellbuf+REC_HDR+2,x
        beq x
        sta cellbuf+REC_HDR+2,x
        inc chg
        rts
.endp

; abs: the [absolute] reference at cellbuf+REC_HDR+p
.proc absr
        ldx adj_cell.p
        lda mode
        and #1
        bne c
        lda cellbuf+REC_HDR+1,x
        jsr rmap
        ldx adj_cell.p
        cmp cellbuf+REC_HDR+1,x
        beq x
        sta cellbuf+REC_HDR+1,x
        inc chg
x       rts
c       lda cellbuf+REC_HDR+2,x
        jsr rmap
        ldx adj_cell.p
        cmp cellbuf+REC_HDR+2,x
        beq x
        sta cellbuf+REC_HDR+2,x
        inc chg
        rts
.endp

; ---------------------------------------------------------------------------
; shift_rows: insert (mode 0) or delete (mode 2) row 'at' in the index
.proc shift_rows
        lda mode
        bne del
        lda #SHEET_ROWN-1       ; insert: the last row falls off the sheet
        jsr clear_row_cells
        lda used_r              ; rows used_r-1 .. at move down one
        cmp #SHEET_ROWN
        bcc u1
        lda #SHEET_ROWN-1
u1      sta r
dn      lda r
        beq z0
        cmp at
        beq z1
        bcc z1
        dec r
        lda r
        jsr row_rd
        lda r
        clc
        adc #1
        jsr row_wr
        jmp dn
z0      lda at                  ; (at = 0 and r = 0)
z1      lda at
        jsr row_zero
        inc used_r              ; (at most 255)
        bne ok
        lda #SHEET_ROWN
        sta used_r
ok      jmp map_screen
del     lda at                  ; delete: its cells go, rows after move up
        jsr clear_row_cells
        lda at
        sta r
up      lda r
        clc
        adc #1
        cmp used_r
        bcs last
        jsr row_rd
        lda r
        jsr row_wr
        inc r
        bne up
last    lda r
        jsr row_zero
        jmp map_screen
r       dta 0
.endp

; shift_cols: insert (mode 1) or delete (mode 3) column 'at' in every row,
; with the column widths and own-width marks
.proc shift_cols
        lda mode
        cmp #1
        bne del
        lda #SHEET_COLS-1       ; insert: the last column falls off
        jsr clear_col_cells
        jmp rows
del     lda at
        jsr clear_col_cells
rows    lda #0
        sta r
rl      lda r
        cmp used_r
        bcs wid
        jsr row_rd
        lda mode
        cmp #1
        bne rd
        lda at                  ; insert: entries at..126 -> at+1..127
        asl @
        clc
        adc #2
        bcs mz                  ; (column 127: nothing moves)
        sta lo
        ldx #SHEET_COLS*2-1
mi      lda ROWBUF-2,x
        sta ROWBUF,x
        cpx lo
        beq mz
        dex
        bne mi
mz      lda at
        asl @
        tax
        lda #0
        sta ROWBUF,x
        sta ROWBUF+1,x
        jmp wr
rd      lda at                  ; delete: entries at+1..127 -> at..126
        asl @
        tax
md      cpx #SHEET_COLS*2-2
        bcs mdz
        lda ROWBUF+2,x
        sta ROWBUF,x
        inx
        bne md
mdz     lda #0
        sta ROWBUF+SHEET_COLS*2-2
        sta ROWBUF+SHEET_COLS*2-1
wr      lda r
        jsr row_wr
        inc r
        bne rl
wid     jsr own_unpack          ; widths and own-width marks move too
        lda mode
        cmp #1
        bne wd
        ldx #SHEET_COLS-1
wi      cpx at
        beq wiz
        lda colw-1,x
        sta colw,x
        lda OWNB-1,x
        sta OWNB,x
        dex
        bne wi
wiz     lda gwid
        sta colw,x
        lda #0
        sta OWNB,x
        lda used_c
        cmp #SHEET_COLS
        bcs pk
        inc used_c
        bcc pk
wd      ldx at
wdl     cpx #SHEET_COLS-1
        beq wdz
        lda colw+1,x
        sta colw,x
        lda OWNB+1,x
        sta OWNB,x
        inx
        bne wdl
wdz     lda gwid
        sta colw,x
        lda #0
        sta OWNB,x
pk      jsr own_pack
        jmp map_screen
r       dta 0
lo      dta 0
.endp

; clear_row_cells: erase every cell of row A (their records are freed)
.proc clear_row_cells
        sta st_r
        lda #0
        sta st_c
l       lda st_c
        cmp used_c
        bcs x
        jsr cell_erase
        inc st_c
        bne l
x       rts
.endp

; clear_col_cells: erase every cell of column A
.proc clear_col_cells
        sta st_c
        lda #0
        sta st_r
l       lda st_r
        cmp used_r
        bcs x
        jsr cell_erase
        inc st_r
        bne l
x       rts
.endp

; row_rd / row_wr / row_zero: index row A <-> ROWBUF, or cleared
.proc ixrow_map
        pha
        lsr @
        lsr @
        lsr @
        lsr @
        clc
        adc #INDEX_BANK0
        jsr vbxe_bank
        pla
        and #$0F
        ora #>WIN
        rts
.endp
.proc row_rd
        jsr ixrow_map
        sta s+2
        ldx #0
s       lda $FF00,x
        sta ROWBUF,x
        inx
        bne s
        rts
.endp
.proc row_wr
        jsr ixrow_map
        sta d+2
        ldx #0
l       lda ROWBUF,x
d       sta $FF00,x
        inx
        bne l
        rts
.endp
.proc row_zero
        jsr ixrow_map
        sta d+2
        ldx #0
        txa
d       sta $FF00,x
        inx
        bne d
        rts
.endp

; own_unpack / own_pack: colown bits <-> OWNB (one byte a column)
.proc own_unpack
        ldx #SHEET_COLS-1
l       txa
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
        sta OWNB,x
        dex
        bpl l
        rts
t       dta 0
.endp
.proc own_pack
        ldx #15
        lda #0
z       sta colown,x
        dex
        bpl z
        ldx #SHEET_COLS-1
l       lda OWNB,x
        beq n
        stx t
        jsr set_own
        ldx t
n       dex
        bpl l
        rts
t       dta 0
.endp

; ===========================================================================
; text and parsing for the dialogs

; sel_txt: ibuf = the selection as A1:B5, or the cursor's cell
.proc sel_txt
        lda #0
        sta ilen
        lda sel_on
        beq cur_txt
        jsr sel_bounds
        lda c1
        ldx r1
        jsr cell_txt
        lda c1
        cmp c2
        bne two
        lda r1
        cmp r2
        beq x
two     lda #':'
        jsr ib_put
        lda c2
        ldx r2
        jmp cell_txt
x       rts
.endp
cur_txt lda cur_c
        ldx cur_r
        jmp cell_txt

; cell_txt: column A, row X (0-based) added to ibuf as text (A1)
.proc cell_txt
        stx r
        jsr colname
        ldx #0
c       lda cn_buf,x
        clc
        adc #$20                ; internal -> ATASCII capitals
        jsr ib_put
        inx
        cpx cn_len
        bne c
        lda r
        clc
        adc #1
        sta NUM
        lda #0
        adc #0
        sta NUM+1
        jsr num_dec
        ldx #0
d       lda dbuf,x
        clc
        adc #$20
        jsr ib_put
        inx
        cpx dlen
        bne d
        rts
r       dta 0
.endp
.proc ib_put                    ; (keeps X)
        ldy ilen
        cpy #ILEN_MAX
        bcs x
        sta ibuf,y
        inc ilen
x       rts
.endp
col_txt0                        ; ibuf = column A's letters
        ldx #0
        stx ilen
        jsr colname
        ldx #0
ct      lda cn_buf,x
        clc
        adc #$20
        jsr ib_put
        inx
        cpx cn_len
        bne ct
        rts
row_txt0                        ; ibuf = row A's number
        ldx #0
        stx ilen
        clc
        adc #1
        sta NUM
        lda #0
        adc #0
        sta NUM+1
        jsr num_dec
        ldx #0
rt      lda dbuf,x
        clc
        adc #$20
        jsr ib_put
        inx
        cpx dlen
        bne rt
        rts

; ask_rng: prompt A lo / X hi; ibuf offered -> pr_c1..pr_c2, pr_r1..pr_r2
; (a cell, or two corners in any order). C set = Esc or not a range
.proc ask_rng
        sta ask_p
        stx ask_p+1
        jsr ask
        jcs x
        ldx #0                  ; split at ':'
s       cpx ilen
        beq one
        lda ibuf,x
        cmp #':'
        beq two
        inx
        bne s
one     jsr parse_cell
        jcs bad
        lda rd_col
        sta pr_c1
        sta pr_c2
        lda rd_row
        sta pr_r1
        sta pr_r2
        clc
        rts
two     stx k                   ; first corner: ibuf before ':'
        lda ilen
        sta full
        stx ilen
        jsr parse_cell
        bcs bad2
        lda rd_col
        sta pr_c1
        lda rd_row
        sta pr_r1
        ldx k                   ; second: after it, moved to the front
        ldy #0
mv      inx
        cpx full
        bcs mvd
        lda ibuf,x
        sta ibuf,y
        iny
        bne mv
mvd     sty ilen
        jsr parse_cell
        bcs bad
        lda rd_col              ; corners in order
        cmp pr_c1
        bcs c2
        ldx pr_c1
        stx pr_c2
        sta pr_c1
        jmp r
c2      sta pr_c2
r       lda rd_row
        cmp pr_r1
        bcs r2
        ldx pr_r1
        stx pr_r2
        sta pr_r1
        clc
        rts
r2      sta pr_r2
        clc
        rts
bad2    lda full
        sta ilen
bad     ldx #<s_badcell
        lda #>s_badcell
        jsr status_msg
        sec
x       rts
k       dta 0
full    dta 0
.endp

; ask_row / ask_col: prompt A lo / X hi -> A = row (0-based) or column.
; C set = Esc or not valid
.proc ask_row
        sta ask_p
        stx ask_p+1
        jsr ask
        bcs x
        lda ilen                ; "A" + the number makes a cell address
        beq bad
        tax
        inc ilen
sh      lda ibuf-1,x
        sta ibuf,x
        dex
        bne sh
        lda #'A'
        sta ibuf
        jsr parse_cell
        bcs bad
        lda rd_row
        clc
        rts
bad     jmp e_bad
x       rts
.endp
.proc ask_col
        sta ask_p
        stx ask_p+1
        jsr ask
        bcs x
        ldx ilen                ; letters + "1" make a cell address
        lda #'1'
        sta ibuf,x
        inc ilen
        jsr parse_cell
        bcs bad
        lda rd_col
        clc
        rts
bad     jmp e_bad
x       rts
.endp
e_bad   ldx #<s_badcell
        lda #>s_badcell
        jsr status_msg
        sec
        rts

; pick2: (as in cmd1) a box with the line at A lo / X hi; one of the keys at
; k_tab2+Y -> A (ATASCII, capitals). C set = Esc
.proc pick2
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
kk      lda k_tab2,x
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

k_tab2
k_rc    dta c'RC',0

mode    dta 0                   ; 0 insert row, 1 insert column, 2 delete row, 3 delete column
at      dta 0
lim     dta 0
chg     dta 0
oc      dta 0
orow    dta 0
nc      dta 0
nr      dta 0
pr_c1   dta 0
pr_c2   dta 0
pr_r1   dta 0
pr_r2   dta 0
sc1     dta 0
sc2     dta 0
sr1     dta 0
sr2     dta 0
wdt     dta 0
hgt     dta 0
dc      dta 0
dr      dta 0

s_cfrom dta d'Copy which cells? (A1 or A1:B5)',$FF
s_cto   dta d'To which cell(s)?',$FF
s_mfrom dta d'Move which cells?',$FF
s_mto   dta d'To which cell (top left)?',$FF
s_rowcol dta $FE,d'R Row   or   ',$FE,d'C Column',$FF
s_atrow dta d'Which row?',$FF
s_atcol dta d'Which column?',$FF
