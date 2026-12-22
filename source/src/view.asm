; ---------------------------------------------------------------------------
; view.asm - the sheet window: cursor, scrolling, column widths (milestone 2)
;
; State: cursor cell (cur_c 0-127, cur_r 0-254), top-left cell of the window
; (left_c, top_r) and a width for every column (colw). layout works out which
; columns fit across the 76 characters right of the row numbers.
; ---------------------------------------------------------------------------

; ---------------------------------------------------------------------------
; Panes (milestone 7): the sheet area shows one pane, or two when the window
; is split. The active pane's state is in the block at "pane" (cursor, top-left
; cell, screen rectangle, fixed titles); the other pane's is in pane2, and
; swap_pane exchanges them. layout works out, for the active pane, which sheet
; columns are on screen: vis_x / vis_w / vis_c per visible slot (title
; columns first, vis_t of them), and the rows: ttr title rows, then sh rows
; scrolling from top_r.
; ---------------------------------------------------------------------------

; view_init: cursor and window at A1, one pane, headings on, default widths
.proc view_init
        ldx #PANE_SZ-1
lp      lda pane_def,x
        sta pane,x
        dex
        bpl lp
        lda #0
        sta split
        sta synch
        lda #1
        sta heads
        lda #ROWNUM_W
        sta rn_w
        ldx #SHEET_COLS-1
        lda #DEF_COLW
cw      sta colw,x
        dex
        bpl cw
        rts
.endp
pane_def dta 0, 0, 0, 0, ROW_COLHDR, ROW_SHEET, SHEET_ROWS, 0, SCR_COLS, 0, 0, 0, 0

; view_draw: draw the whole window (headings, rows, cursor, entry line)
.proc view_draw
        lda #SCR_BANK
        jsr vbxe_bank
        jsr ensure
full    jsr draw_panes
        jsr draw_sel
        jmp draw_cursor
.endp

; draw_panes: every pane: column letters and rows (the active pane last laid out)
.proc draw_panes
        jsr draw_pane
        lda split
        beq x
        jsr swap_pane
        jsr layout
        jsr draw_pane
        jsr swap_pane
        jmp layout
x       rts
.endp

draw_pane jsr draw_colhdr
        jmp draw_rows

; swap_pane: exchange the active pane's state with the other pane's
.proc swap_pane
        ldx #PANE_SZ-1
lp      lda pane,x
        ldy pane2,x
        sta pane2,x
        tya
        sta pane,x
        dex
        bpl lp
        rts
.endp

; layout: rows (ttr, sh) and visible columns (vis_*, vis_t, vis_n, ns) of the
; active pane. Title columns must leave room for at least one more character;
; the first scrolling column is always shown, cut short if it does not fit.
.proc layout
        ldx p_h                 ; title rows: at most p_h-1
        dex
        txa
        cmp t_rn
        bcc r1
        lda t_rn
r1      sta ttr
        eor #$FF
        sec
        adc p_h
        sta sh
        lda p_x0
        clc
        adc rn_w
        sta lx
        ldx p_x1
        dex
        stx lim
        ldx #0
        lda t_cn
        sta n
        ldy t_c0
tl      lda n
        beq sc
        jsr slot
        bcs sc
        dec n
        iny
        bpl tl
sc      stx vis_t
        inc lim
        ldy left_c
sl      cpy #SHEET_COLS
        bcs done
        jsr slot
        bcs last
        iny
        bne sl
last    cpx vis_t               ; nothing scrolls yet: this one, cut short
        bne done
        lda lim
        sec
        sbc lx
        beq done
        sta vis_w,x
        lda lx
        sta vis_x,x
        tya
        sta vis_c,x
        inx
done    stx vis_n
        txa
        sec
        sbc vis_t
        sta ns
        rts
; slot: sheet column Y at lx, if it fits by lim. C set = it does not
slot    lda lx
        clc
        adc colw,y
        cmp lim
        beq fit
        bcs no
fit     pha
        lda colw,y
        sta vis_w,x
        lda lx
        sta vis_x,x
        tya
        sta vis_c,x
        pla
        sta lx
        inx
        clc
        rts
no      sec
        rts
lx      dta 0
lim     dta 0
n       dta 0
.endp

; ensure: move the window so the cursor cell is visible, and run layout
.proc ensure
        jsr layout
        lda cur_r               ; rows: top_r <= cur_r < top_r+sh
        cmp top_r
        bcs r1
        sta top_r
r1      sec
        sbc top_r
        cmp sh
        bcc r2
        lda cur_r
        sec
        sbc sh
        adc #0
        sta top_r
r2      lda top_r               ; and the last row shown is on the sheet
        clc
        adc sh
        bcc c0
        lda #SHEET_ROWN
        sec
        sbc sh
        sta top_r
c0      lda cur_c               ; columns: left_c <= cur_c < left_c+ns
        cmp left_c
        bcs c1
        sta left_c
c1      jsr layout
        lda left_c
        clc
        adc ns
        bcs ok
        cmp cur_c
        beq more
        bcs ok
more    inc left_c
        jmp c1
ok      ldx split               ; synched panes share rows (side by side) or
        beq x                   ; columns (one above the other)
        lda synch
        beq x
        dex
        bne h
        lda top_r
        sta pane2+3
        rts
h       lda left_c
        sta pane2+2
x       rts
.endp

; clampv: after a pane change, keep its cursor inside what it shows
.proc clampv
        jsr layout
        lda cur_r
        cmp top_r
        bcs r1
        lda top_r
r1      tax
        sec
        sbc top_r
        cmp sh
        bcc r2
        lda top_r
        clc
        adc sh
        tax
        dex
r2      stx cur_r
        lda cur_c
        cmp left_c
        bcs c1
        lda left_c
c1      tax
        sec
        sbc left_c
        cmp ns
        bcc c2
        lda left_c
        clc
        adc ns
        tax
        dex
c2      stx cur_c
        rts
.endp

; pane_switch: SELECT - the cursor goes to the other pane
.proc pane_switch
        lda split
        beq x
        jsr swap_pane
        jsr clampv
        lda #0
        sta sel_on
        jmp view_draw
x       rts
.endp

; srow: pane row A -> sheet row A. C set = past the end of the sheet
.proc srow
        cmp ttr
        bcs s
        adc t_r0
        rts
s       sbc ttr
        clc
        adc top_r
        bcs x
        cmp #SHEET_ROWN
x       rts
.endp

; colname: column A (0-127) -> cn_buf (internal codes), cn_len 1 or 2
.proc colname
        cmp #26
        bcs two
        clc
        adc #$21                ; internal 'A'
        sta cn_buf
        lda #1
        sta cn_len
        rts
two     ldx #0
d26     cmp #26
        bcc dn
        sbc #26
        inx
        bne d26
dn      clc
        adc #$21
        sta cn_buf+1
        txa
        clc
        adc #$20                ; 1 -> 'A'
        sta cn_buf
        lda #2
        sta cn_len
        rts
.endp

; draw_colhdr: column letters centred over each visible column (a plain
; bar when headings are off)
.proc draw_colhdr
        ldx p_hdr
        bmi done
        stx CUR_ROW
        lda #ATTR_HEAD
        sta CUR_ATTR
        lda p_x0
        ldx p_x1
        jsr scr_span
        lda heads
        beq done
        ldx #0
lp      cpx vis_n
        beq done
        stx hx
        lda vis_c,x
        jsr colname
        ldx hx
        lda vis_w,x
        sec
        sbc cn_len
        bcs fits
        lda #1                  ; width 1, two letters: show the first
        sta cn_len
        lda #0
fits    lsr @
        clc
        adc vis_x,x
        sta CUR_COL
        lda cn_buf
        jsr scr_char
        lda cn_len
        cmp #2
        bne nx
        lda cn_buf+1
        jsr scr_char
nx      ldx hx
        inx
        bne lp
done    rts
hx      dta 0
.endp

; draw_rows: the pane's rows: row number, then the cells
.proc draw_rows
        lda #0
        sta ROWCNT
lp      lda ROWCNT
        cmp p_h
        beq x
        clc
        adc p_y0
        sta CUR_ROW
        lda #ATTR_CELL
        sta CUR_ATTR
        lda p_x0
        ldx p_x1
        jsr scr_span
        lda ROWCNT
        jsr srow
        sta rc_r
        bcs nx
        lda heads
        beq cells
        lda #ATTR_HEAD
        sta CUR_ATTR
        lda p_x0
        sta CUR_COL
        ldx rc_r
        inx
        stx NUM
        lda #0
        sta NUM+1
        ldx #3
        jsr scr_numw
        lda #0
        jsr scr_char
cells   jsr draw_row_cells
nx      inc ROWCNT
        bne lp
x       rts
.endp
rc_r    dta 0

; cell_attr: set attribute A over cell (ca_c, ca_r) if it is in the scrolling
; part of the pane
.proc cell_attr
        sta at
        lda ca_r
        sec
        sbc top_r
        bcc off
        cmp sh
        bcs off
        clc
        adc ttr
        adc p_y0
        sta CUR_ROW
        lda ca_c
        sec
        sbc left_c
        bcc off
        clc
        adc vis_t
        cmp vis_n
        bcs off
        tax
        lda vis_x,x
        sta CUR_COL
        lda vis_w,x
        tax
        lda at
        jmp scr_attr
off     rts
at      dta 0
.endp

; draw_cursor: cursor bar on the current cell, then the entry line
.proc draw_cursor
        lda cur_c
        sta ca_c
        lda cur_r
        sta ca_r
        lda #ATTR_CURSOR
        jsr cell_attr
        jmp draw_entry
.endp

; ---------------------------------------------------------------------------
; view_key: act on key code A (from CH). Unknown keys are ignored.
.proc view_key
        ldx cur_c
        stx old_c
        ldx cur_r
        stx old_r
        ldx top_r
        stx old_top
        ldx left_c
        stx old_left
        ldx #0
        stx wchg
        ldx #nkeys-1
find    cmp keytab,x
        beq hit
        dex
        bpl find
        cmp #$0C                ; Return: edit this cell
        bne o1
        jmp edit_cell
o1      cmp #$26                ; /: a SynCalc expert command
        bne o1b
        jmp act_expert
o1b     cmp #$74                ; Shift+Delete: erase this cell
        bne o2
        jmp erase_cell
o2      jsr key_ascii           ; a character starts a new entry
        bcs o3
        jmp edit_new
o3      rts
hit     ldy sel_on              ; moving with the keyboard ends a selection
        beq h2
        ldy #0
        sty sel_on
        inc wchg
h2      txa
        asl @
        tax
        lda keyjmp+1,x
        pha
        lda keyjmp,x
        pha
        rts                     ; jump to the handler
.endp

; view_update: after a move, redraw only what changed
.proc view_update
        lda #SCR_BANK
        jsr vbxe_bank
        jsr ensure
        lda wchg
        bne full
        lda top_r
        cmp old_top
        bne full
        lda left_c
        cmp old_left
        bne full
        lda old_c               ; same window: just move the cursor bar
        sta ca_c
        lda old_r
        sta ca_r
        lda #ATTR_CELL
        jsr cell_attr
        jmp draw_cursor
full    jmp view_draw.full
.endp

; key handlers: each changes the state and ends in view_update
k_up  lda #1
        sta last_dir
        lda cur_r
        beq kx
        dec cur_r
kx      jmp view_update

k_down  lda #0
        sta last_dir
        lda cur_r
        cmp #SHEET_ROWN-1
        bcs kx
        inc cur_r
        jmp view_update

k_left  lda #2
        sta last_dir
        lda cur_c
        beq kx
        dec cur_c
        jmp view_update

k_right  lda #3
        sta last_dir
        lda cur_c
        cmp #SHEET_COLS-1
        bcs kx
        inc cur_c
        jmp view_update

k_pgup  lda cur_r               ; up one screen, cursor keeps its place on screen
        sec
        sbc sh
        bcs pu1
        lda #0
pu1     sta cur_r
        lda top_r
        sec
        sbc sh
        bcs pu2
        lda #0
pu2     sta top_r
        jmp view_update

k_pgdn  lda cur_r
        clc
        adc sh
        bcs pd0                 ; past 255: clamp
        cmp #SHEET_ROWN
        bcc pd1
pd0     lda #SHEET_ROWN-1
pd1     sta cur_r
        lda top_r
        clc
        adc sh
        bcc pd2
        lda #$FF                ; (ensure keeps the last row on the sheet)
pd2     sta top_r
        jmp view_update

k_pglft lda cur_c               ; left one screen of columns
        sec
        sbc ns
        bcs pl1
        lda #0
pl1     sta cur_c
        lda left_c
        sec
        sbc ns
        bcs pl2
        lda #0
pl2     sta left_c
        jmp view_update

k_pgrt  lda cur_c
        clc
        adc ns
        cmp #SHEET_COLS
        bcc pr1
        lda #SHEET_COLS-1
pr1     sta cur_c
        lda left_c
        clc
        adc ns
        cmp #SHEET_COLS
        bcc pr2
        lda #SHEET_COLS-1
pr2     sta left_c
        jmp view_update

k_home  lda #0
        sta cur_c
        sta cur_r
        sta left_c
        sta top_r
        jmp view_update

k_narrow ldx cur_c
        lda colw,x
        cmp #2
        bcc kx2
        dec colw,x
        jsr set_own             ; this column now has its own width
        inc wchg
kx2     jmp view_update

k_widen ldx cur_c
        lda colw,x
        cmp #MAX_COLW
        bcs kx2
        inc colw,x
        jsr set_own
        inc wchg
        jmp view_update

; key codes (CH values): Ctrl = $80, Shift = $40
keytab  dta $8E, $8F, $86, $87          ; Ctrl + up down left right
        dta $CE, $CF, $C6, $C7          ; Shift+Ctrl + arrows: a screen at a time
        dta $2C, $6C                    ; Tab, Shift+Tab: right, left
        dta $76                         ; Shift+Clear: home (A1)
        dta $A0, $A2                    ; Ctrl+, and Ctrl+. : narrow, widen column
        dta $85                         ; Ctrl+K: key click on/off
nkeys   = * - keytab
keyjmp  dta a(k_up-1), a(k_down-1), a(k_left-1), a(k_right-1)
        dta a(k_pgup-1), a(k_pgdn-1), a(k_pglft-1), a(k_pgrt-1)
        dta a(k_right-1), a(k_left-1)
        dta a(k_home-1)
        dta a(k_narrow-1), a(k_widen-1)
        dta a(act_click-1)

s_width dta d'Width ',$FF

; ---------------------------------------------------------------------------
; selection: anchor (sel_c, sel_r) to the cursor, shown in ATTR_RANGE

; sel_bounds: c1..c2, r1..r2 of the selection
.proc sel_bounds
        lda sel_c
        ldx cur_c
        cmp cur_c
        bcc c
        txa
        ldx sel_c
c       sta c1
        stx c2
        lda sel_r
        ldx cur_r
        cmp cur_r
        bcc r
        txa
        ldx sel_r
r       sta r1
        stx r2
        rts
.endp
c1      dta 0
c2      dta 0
r1      dta 0
r2      dta 0

; draw_sel: colour the selected cells that are on screen
.proc draw_sel
        lda sel_on
        beq x
        jsr sel_bounds
        lda r1
        sta ca_r
rl      lda c1
        sta ca_c
cl      lda #ATTR_RANGE
        jsr cell_attr
        lda ca_c
        cmp c2
        beq rn
        inc ca_c
        bne cl
rn      lda ca_r
        cmp r2
        beq x
        inc ca_r
        bne rl
x       rts
.endp

; ptr_cell: sheet cell under the pointer in the active pane -> pc_c, pc_r.
; C set = not a cell of this pane
.proc ptr_cell
        lda my
        sec
        sbc p_y0
        bcc no
        cmp p_h
        bcs no
        jsr srow
        bcs no
        sta pc_r
        ldx #0
lp      cpx vis_n
        beq no
        lda mx
        cmp vis_x,x
        bcc no
        sbc vis_x,x
        cmp vis_w,x
        bcc yes
        inx
        bne lp
yes     lda vis_c,x
        sta pc_c
        clc
        rts
no      sec
        rts
.endp
pc_c    dta 0
pc_r    dta 0

; mouse_sheet: press = move the cursor there and start a selection;
; drag = extend it; release = finish
.proc mouse_sheet
        lda m_down
        bne press
        lda m_up
        beq mv
        lda #0
        sta dragging
        rts
mv      lda dragging
        beq x
        lda m_moved
        beq x
        jsr ptr_cell
        bcs x
        lda pc_c
        cmp cur_c
        bne d1
        lda pc_r
        cmp cur_r
        beq x
d1      lda #1
        sta sel_on
        jmp set_cur
press   jsr ptr_cell
        bcc p2
        lda split               ; in the other pane? it becomes the active one
        beq x
        jsr swap_pane
        jsr layout
        jsr ptr_cell
        bcc p1
        jsr swap_pane
        jmp layout
p1      lda #1
        sta wipe
p2      lda #1
        sta dragging
        lda pc_c
        sta sel_c
        lda pc_r
        sta sel_r
        lda sel_on              ; a selection on screen: redraw it away
        ora wipe
        sta wipe
        lda #0
        sta sel_on
        jmp set_cur
x       rts
.endp
dragging dta 0
wipe    dta 0

; drag_edge: (every pass of the main loop) while a selection is being dragged
; with the pointer past the pane's edge - on the column letters or above,
; below its last row, on the row numbers or the screen's left column, or on
; its rightmost column - the cursor steps that way every 4 frames, so the
; sheet scrolls and the selection grows, as long as the button is held
.proc drag_edge
        lda dragging
        beq x
        lda m_btn
        bne d0
        sta dragging            ; (released without our seeing it)
x       rts
d0      lda RTCLOK+2
        sec
        sbc de_t
        cmp #4
        bcc x
        ldx cur_c
        ldy cur_r
        lda my                  ; up
        cmp p_y0
        bcs d1
        cpy #0
        beq d2
        dey
        jmp d2
d1      lda p_y0                ; down
        clc
        adc p_h
        sta t
        lda my
        cmp t
        bcc d2
        cpy #254
        bcs d2
        iny
d2      lda mx                  ; left
        beq d3
        cmp vis_x
        bcs d4
d3      cpx #0
        beq d5
        dex
        jmp d5
d4      lda p_x1                ; right
        sec
        sbc #1
        cmp mx
        bcc d6
        bne d5
d6      cpx #SHEET_COLS-1
        bcs d5
        inx
d5      cpx cur_c
        bne go
        cpy cur_r
        beq x
go      stx pc_c
        sty pc_r
        lda RTCLOK+2
        sta de_t
        lda #1
        sta sel_on
        jsr ptr_hide
        jsr set_cur
        jmp ptr_show
t       dta 0
.endp
de_t    dta 0

; set_cur: move the cursor to (pc_c, pc_r) and redraw
.proc set_cur
        ldx cur_c
        stx old_c
        ldx cur_r
        stx old_r
        ldx top_r
        stx old_top
        ldx left_c
        stx old_left
        lda sel_on
        ora wipe
        sta wchg
        lda #0
        sta wipe
        lda pc_c
        sta cur_c
        lda pc_r
        sta cur_r
        jmp view_update
.endp

; view state
sel_on  dta 0
sel_c   dta 0
sel_r   dta 0
pane                            ; the active pane (swap_pane order matters)
cur_c   dta 0
cur_r   dta 0
left_c  dta 0
top_r   dta 0
p_hdr   dta ROW_COLHDR          ; screen row of the column letters ($FF none)
p_y0    dta ROW_SHEET           ; first screen row of cells
p_h     dta SHEET_ROWS          ; rows of cells
p_x0    dta 0                   ; screen columns p_x0 .. p_x1-1
p_x1    dta SCR_COLS
t_r0    dta 0                   ; fixed title rows t_r0 .. t_r0+t_rn-1
t_rn    dta 0
t_c0    dta 0                   ; fixed title columns
t_cn    dta 0
PANE_SZ = * - pane
pane2   .ds PANE_SZ             ; the other pane
split   dta 0                   ; 0 one pane, 1 side by side, 2 one above the other
synch   dta 0                   ; panes scroll together
heads   dta 1                   ; row and column headings shown
rn_w    dta ROWNUM_W            ; width of the row numbers (0 when off)
ttr     dta 0                   ; title rows shown
sh      dta SHEET_ROWS          ; rows that scroll
ns      dta 0                   ; columns that scroll (visible)
vis_t   dta 0                   ; title columns visible
old_c   dta 0
old_r   dta 0
old_left dta 0
old_top dta 0
wchg    dta 0
ca_c    dta 0
ca_r    dta 0
vis_n   dta 0
cn_buf  dta 0, 0
cn_len  dta 0
colw    .ds SHEET_COLS
vis_x   = $0600                 ; per visible column: screen x, width, sheet
vis_w   = $0650                 ; column (page 6, free under MyDOS and SDX)
vis_c   = $06A0
