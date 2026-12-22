; ---------------------------------------------------------------------------
; cmd3.asm - overlay OV_CMD3 (milestone 7 step 3): Command > Titles, Window,
; Headings and Sort.
;
; Titles fix the rows above the cursor and/or the columns left of it (as far
; as the pane shows them) so they stay put while the rest scrolls. They
; belong to the pane the cursor is in.
; Window splits the screen at the cursor: side by side (the cursor's column
; starts the right pane) or one above the other (the cursor's row starts the
; lower pane). Synched panes scroll together (rows when side by side,
; columns when one above the other). SELECT, or a click, moves between them.
; Sort orders the rows of a block on one column, ascending or descending,
; and writes the results (values, not formulas) at a target cell: blanks
; first, then numbers, then labels by their characters (capitals before
; small letters), as SynCalc's manual describes. Equal keys keep their order.
; ---------------------------------------------------------------------------

PO_CC    = 0                     ; offsets in a pane block
PO_CR    = 1
PO_LC    = 2
PO_TR    = 3
PO_HDR   = 4
PO_Y0    = 5
PO_H     = 6
PO_X0    = 7
PO_X1    = 8
KEY_BANK = $0F                  ; VRAM $0F000: sort keys, 16 bytes per row (overlays: banks 2+)

; ===========================================================================
; x_heads: Command > Headings - row numbers and column letters on or off
.proc x_heads
        lda heads
        eor #1
        sta heads
        beq off
        lda #ROWNUM_W
off     sta rn_w
        jsr geom
        jmp redraw3
.endp

; x_titles: Command > Titles
.proc x_titles
        lda #<s_titl
        ldx #>s_titl
        ldy #k_titl-k_tab3
        jsr pick3
        jcs x
        sta k
        cmp #'C'
        bne set
        lda t_rn                ; cancel: the window shows them again in place
        beq c1
        lda t_r0
        sta top_r
c1      lda t_cn
        beq c2
        lda t_c0
        sta left_c
c2      lda #0
        sta t_rn
        sta t_cn
        beq redraw3
set     lda k                   ; check first, then change
        cmp #'V'
        beq v1
        lda cur_r
        cmp top_r
        beq bad_r
v1      lda k
        cmp #'H'
        beq h2
        lda cur_c
        cmp left_c
        beq bad_c
        lda left_c              ; columns left of the cursor
        sta t_c0
        lda cur_c
        sec
        sbc left_c
        sta t_cn
        lda cur_c
        sta left_c
        lda k
        cmp #'V'
        beq redraw3
h2      lda top_r               ; rows above the cursor
        sta t_r0
        lda cur_r
        sec
        sbc top_r
        sta t_rn
        lda cur_r
        sta top_r
        jmp redraw3
bad_r   ldx #<s_tbelow
        lda #>s_tbelow
        jmp status_msg
bad_c   ldx #<s_tright
        lda #>s_tright
        jmp status_msg
x       rts
k       dta 0
.endp

redraw3 lda #0
        sta sel_on
        inc wchg
        jsr view_draw
        jmp draw_status

; x_window: Command > Window
.proc x_window
        lda #<s_wtype
        ldx #>s_wtype
        ldy #k_wtype-k_tab3
        jsr pick3
        jcs x
        sta k
        cmp #'S'
        bne two
        lda #0                  ; one pane: the one with the cursor
        sta split
        sta synch
        jsr geom
        jmp redraw3
two     lda #<s_synch
        ldx #>s_synch
        ldy #k_synch-k_tab3
        jsr pick3
        jcs x
        ldx #0
        cmp #'S'
        bne s1
        inx
s1      stx sy
        lda #0                  ; from one pane, laid out as it is now
        sta split
        sta synch
        jsr geom
        lda #SCR_BANK
        jsr vbxe_bank
        jsr ensure
        ldx #PANE_SZ-1          ; the other pane starts as a copy
cp      lda pane,x
        sta pane2,x
        dex
        bpl cp
        lda k
        cmp #'V'
        beq vert
        lda cur_r               ; one above the other: the cursor's screen row
        sec                     ; heads the lower pane
        sbc top_r
        clc
        adc ttr
        adc p_y0
        cmp #4
        bcs h1
        lda #4
h1      cmp #22
        bcc h2
        lda #21
h2      sta spl
        lda cur_r
        sta top_r
        lda #0                  ; (marks the active pane as the second)
        sta pane2+PO_Y0
        lda #1
        sta p_y0
        lda #2
        bne go
vert    lda cur_c               ; side by side: the cursor's column starts
        sec                     ; the right pane
        sbc left_c
        clc
        adc vis_t
        tax
        lda vis_x,x
        cmp #6
        bcs v1
        lda #6
v1      cmp #75
        bcc v2
        lda #74
v2      sta spl
        lda cur_c
        sta left_c
        lda #0
        sta pane2+PO_X0
        lda #1
        sta p_x0
go      sta split
        lda sy
        sta synch
        jsr geom
        jsr swap_pane           ; the other pane's cursor stays in its view
        jsr clampv
        jsr swap_pane
        jmp redraw3
x       rts
k       dta 0
sy      dta 0
.endp

; geom: the screen rectangles of the panes, from split, spl and heads. When
; split, the first pane (left or upper) is told apart by its smaller x0 / y0.
.proc geom
        ldx #ROW_COLHDR         ; first pane, and the second to start with
        ldy #ROW_SHEET
        lda heads
        bne g0
        ldx #$FF
        dey
g0      stx g1
        stx g2
        sty g1+1
        sty g2+1
        lda #ROW_STATUS
        sec
        sbc g1+1
        sta g1+2
        sta g2+2
        lda #0
        sta g1+3
        sta g2+3
        lda #SCR_COLS
        sta g1+4
        sta g2+4
        lda split
        beq one
        cmp #1
        beq vert
        lda spl                 ; one above the other
        sec
        sbc g1+1
        sta g1+2
        lda spl
        sta g2
        tax
        inx
        stx g2+1
        lda #ROW_STATUS-1
        sec
        sbc spl
        sta g2+2
        lda p_y0                ; which pane is the upper one?
        cmp pane2+PO_Y0
        jmp put
vert    lda spl
        sta g1+4
        sta g2+3
        lda p_x0
        cmp pane2+PO_X0
put     bcc one                 ; the active pane is the first
        ldx #4                  ; the active pane is the second
p2      lda g2,x
        sta pane+PO_HDR,x
        lda g1,x
        sta pane2+PO_HDR,x
        dex
        bpl p2
        rts
one     ldx #4
p1      lda g1,x
        sta pane+PO_HDR,x
        lda g2,x
        sta pane2+PO_HDR,x
        dex
        bpl p1
        rts
g1      .ds 5                   ; hdr, y0, h, x0, x1
g2      .ds 5
.endp

; ===========================================================================
; x_sort: Command > Sort
.proc x_sort
        lda #<s_sort
        ldx #>s_sort
        ldy #k_sort-k_tab3
        jsr pick3
        jcs x
        ldx #0
        cmp #'D'
        bne a1
        ldx #$80
a1      stx zdir
        jsr sel_txt3            ; the cells to sort: the selection to start with
        lda #<s_sfrom
        ldx #>s_sfrom
        jsr ask_rng3
        jcs x
        ldx #3                  ; keep the block (pr_* is used again below)
kp      lda zc1,x
        sta zsc1,x
        dex
        bpl kp
        lda #0                  ; the column to sort on: the cursor's
        sta ilen
        lda cur_c
        jsr col_put
        lda #<s_scol
        ldx #>s_scol
        jsr ask_col3
        jcs x
        cmp zsc1
        jcc range
        cmp zsc2
        beq c_ok
        jcs range
c_ok    sta zkc
        lda #0                  ; where to: nothing offered
        sta ilen
        lda #<s_sto
        ldx #>s_sto
        jsr ask_rng3            ; (a single cell)
        jcs x
        lda zc1
        sta ztc
        lda zr1
        sta ztr
        lda zsr2                 ; rows and width of the block
        sec
        sbc zsr1
        sta zn1                  ; rows - 1
        lda zsc2
        sec
        sbc zsc1
        sta zw1                  ; columns - 1
        lda ztr                  ; the result must fit on the sheet
        clc
        adc zn1
        jcs range
        cmp #SHEET_ROWN
        jcs range
        sta ztr2
        lda ztc
        clc
        adc zw1
        cmp #SHEET_COLS
        jcs range
        sta ztc2
        lda ztc                  ; and must not overlap the cells sorted
        cmp zsc2
        beq o1
        bcs no_ov
o1      lda ztc2
        cmp zsc1
        bcc no_ov
        lda ztr
        cmp zsr2
        beq o2
        bcs no_ov
o2      lda ztr2
        cmp zsr1
        bcc no_ov
        ldx #<s_overlap
        lda #>s_overlap
        jmp status_msg

no_ov   ldx #<s_sorting         ; it can take a few seconds
        lda #>s_sorting
        jsr msg3
        lda #0                  ; keys, one per row
        sta i
kl      jsr make_key
        lda i
        cmp zn1
        beq sorted
        inc i
        bne kl
sorted  jsr isort
        lda #0                  ; write the rows out in order
        sta i
ol      ldx i
        lda zidx,x
        clc
        adc zsr1
        sta sr
        lda #0
        sta j
cl      lda zsc1
        clc
        adc j
        sta st_c
        lda sr
        sta st_r
        jsr cell_get
        php
        lda ztc
        clc
        adc j
        sta st_c
        lda ztr
        clc
        adc i
        sta st_r
        plp
        bcs blank
        lda cellbuf
        and #$C0
        cmp #$80
        bne put
        lda #TK_NUM             ; a formula becomes its value
        sta cellbuf+REC_HDR
        ldx #5
v       lda cellbuf+4,x
        sta cellbuf+REC_HDR+1,x
        dex
        bpl v
        lda cellbuf+3
        and #$80
        ora #7
        sta cellbuf+3
put     jsr cell_put
        bcc nx
        jsr redraw3
        ldx #<s_full
        lda #>s_full
        jmp status_msg
blank   jsr erase1
nx      lda j
        cmp zw1
        beq rn
        inc j
        bne cl
rn      lda i
        cmp zn1
        beq done
        inc i
        jne ol
done    jsr recalc_auto
        jmp redraw3
range   ldx #<s_range3
        lda #>s_range3
        jmp status_msg
x       rts
i       dta 0
j       dta 0
sr      dta 0
.endp

; make_key: the sort key of row zr1+i (column zkc) to KEY_BANK + i*16:
; class (0 blank, 1 number, 2 label), then 15 bytes compared in order
.proc make_key
        ldx #15
        lda #0
z       sta zkb,x
        dex
        bpl z
        ldx x_sort.i            ; the index list starts in order
        txa
        sta zidx,x
        clc
        adc zsr1
        sta st_r
        lda zkc
        sta st_c
        jsr cell_get
        bcs st
        lda cellbuf
        and #$C0
        cmp #$40
        beq lab
        cmp #$80
        bne st
        inc zkb                  ; a number: sign flipped, negatives inverted,
        lda cellbuf+4           ; so the bytes compare in numeric order
        bmi neg
        ora #$80
        sta zkb+1
        ldx #1
np      lda cellbuf+4,x
        sta zkb+1,x
        inx
        cpx #6
        bne np
        beq st
neg     ldx #0
nn      lda cellbuf+4,x
        eor #$FF
        sta zkb+1,x
        inx
        cpx #6
        bne nn
        beq st
lab     lda #2
        sta zkb
        lda cellbuf+3
        and #$7F
        cmp #15
        bcc l1
        lda #15
l1      tay
        beq st
        ldx #0
lc      lda cellbuf+REC_HDR,x
        sta zkb+1,x
        inx
        dey
        bne lc
st      lda x_sort.i            ; KEY_BANK + i*16
        jsr kptr
        lda #KEY_BANK
        jsr vbxe_bank
        ldy #15
cp      lda zkb,y
        sta (TMP),y
        dey
        bpl cp
        jmp map_screen
.endp
zkb      .ds 16

; kptr: TMP -> key A in the window
.proc kptr
        pha
        asl @
        asl @
        asl @
        asl @
        sta TMP
        pla
        lsr @
        lsr @
        lsr @
        lsr @
        ora #>WIN
        sta TMP+1
        rts
.endp

; isort: insertion sort of zidx[0..n1] by key (stable)
.proc isort
        lda #KEY_BANK
        jsr vbxe_bank
        lda #1
        sta i
ol      lda i
        cmp zn1
        beq e0
        bcs done
e0      ldx i
        lda zidx,x
        sta v
        stx j
il      ldx j
        beq ins
        lda zidx-1,x
        jsr kptr                ; TMP -> key zidx[j-1]
        lda TMP
        sta TMP+2
        lda TMP+1
        sta TMP+3
        lda v
        jsr kptr                ; TMP -> key v
        ldy #0
c       lda (TMP+2),y
        cmp (TMP),y
        bne diff
        iny
        cpy #16
        bne c
        beq ins                 ; equal: stays after it
diff    ror @                   ; C set: zidx[j-1] > v
        eor zdir                 ; descending ($80 from 'D'): the other way
        bpl ins                 ; (bit 7: C after the compare, flipped for D)
        ldx j
        lda zidx-1,x
        sta zidx,x
        dec j
        jmp il
ins     ldx j
        lda v
        sta zidx,x
        inc i
        bne ol
done    jmp map_screen
v       dta 0
i       dta 0
j       dta 0
.endp

; msg3: a message on the status line without a beep (X lo, A hi)
.proc msg3
        stx SRC
        sta SRC+1
        lda #SCR_BANK
        jsr vbxe_bank
        lda #ATTR_STATUS
        sta CUR_ATTR
        lda #ROW_STATUS
        sta CUR_ROW
        lda #1
        ldx #43
        jsr scr_span
        lda #1
        sta CUR_COL
        ldx SRC
        lda SRC+1
        jmp scr_print
.endp

; ---------------------------------------------------------------------------
; dialogs (as in cmd2, which this overlay cannot call)

sel_txt3
        lda #0
        sta ilen
        lda sel_on
        bne s3
        lda cur_c
        ldx cur_r
        jmp cell_put3
s3      jsr sel_bounds
        lda c1
        ldx r1
        jsr cell_put3
        lda #':'
        jsr ib3
        lda c2
        ldx r2
        jmp cell_put3

; cell_put3: column A, row X added to ibuf as text
.proc cell_put3
        stx r
        jsr col_put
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
        jsr ib3
        inx
        cpx dlen
        bne d
        rts
r       dta 0
.endp

; col_put: column A's letters added to ibuf
.proc col_put
        jsr colname
        ldx #0
c       lda cn_buf,x
        clc
        adc #$20
        jsr ib3
        inx
        cpx cn_len
        bne c
        rts
.endp

.proc ib3                       ; (keeps X)
        ldy ilen
        cpy #ILEN_MAX
        bcs x
        sta ibuf,y
        inc ilen
x       rts
.endp

; ask_rng3: prompt A lo / X hi -> zc1..pr_c2, zr1..pr_r2 (and rd_col,
; rd_row = the first corner). C set = Esc or not a range
.proc ask_rng3
        sta ask_p
        stx ask_p+1
        jsr ask
        jcs x
        ldx #0
s       cpx ilen
        beq one
        lda ibuf,x
        cmp #':'
        beq two
        inx
        bne s
one     jsr parse_cell
        bcs bad
        lda rd_col
        sta zc1
        sta zc2
        lda rd_row
        sta zr1
        sta zr2
        clc
        rts
two     stx k
        lda ilen
        sta full
        stx ilen
        jsr parse_cell
        bcs bad
        lda rd_col
        sta zc1
        lda rd_row
        sta zr1
        ldx k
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
        lda rd_col
        cmp zc1
        bcs c2
        ldx zc1
        stx zc2
        sta zc1
        jmp r
c2      sta zc2
r       lda rd_row
        cmp zr1
        bcs r2
        ldx zr1
        stx zr2
        sta zr1
        clc
        rts
r2      sta zr2
        clc
        rts
bad     ldx #<s_badcell
        lda #>s_badcell
        jsr status_msg
        sec
x       rts
k       dta 0
full    dta 0
.endp

; ask_col3: prompt A lo / X hi -> A = column. C set = Esc or not one
.proc ask_col3
        sta ask_p
        stx ask_p+1
        jsr ask
        bcs x
        ldx ilen
        lda #'1'
        sta ibuf,x
        inc ilen
        jsr parse_cell
        bcs bad
        lda rd_col
        clc
        rts
bad     ldx #<s_badcell
        lda #>s_badcell
        jsr status_msg
        sec
x       rts
.endp

; pick3: a box with the line at A lo / X hi; one of the keys at k_tab3+Y
; -> A (ATASCII, capitals). C set = Esc
.proc pick3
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
kk      lda k_tab3,x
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

k_tab3
k_titl  dta c'VHBC',0
k_wtype dta c'SVH',0
k_synch dta c'SI',0
k_sort  dta c'AD',0

zdir     dta 0                   ; 0 ascending, $80 descending
zkc      dta 0
ztc      dta 0
ztr      dta 0
ztc2     dta 0
ztr2     dta 0
zn1      dta 0
zw1      dta 0
zc1   dta 0                   ; (this order: copied as a block)
zc2   dta 0
zr1   dta 0
zr2   dta 0
zsc1     dta 0                   ; the block sorted
zsc2     dta 0
zsr1     dta 0
zsr2     dta 0

s_titl  dta d'Titles: ',$FE,d'V Columns  ',$FE,d'H Rows  ',$FE,d'B Both  ',$FE,d'C Cancel',$FF
s_tbelow dta d'Put the cursor below the title rows',$FF
s_tright dta d'Put the cursor right of the titles',$FF
s_wtype dta d'Window: ',$FE,d'S Single  ',$FE,d'V Side by side  ',$FE,d'H One above',$FF
s_synch dta d'Panes scroll: ',$FE,d'S Together (synched)  ',$FE,d'I Independently',$FF
s_sort  dta d'Sort: ',$FE,d'A Ascending   ',$FE,d'D Descending',$FF
s_sfrom dta d'Sort which cells? (A1:D10)',$FF
s_scol  dta d'Sort on which column?',$FF
s_sto   dta d'Put the results at which cell?',$FF
s_overlap dta d'The results would cover the cells sorted',$FF
s_sorting dta d'Sorting...',$FF
s_range3 dta d'Out of range',$FF

zidx     .ds 256                 ; row order (0 = first row of the block)
