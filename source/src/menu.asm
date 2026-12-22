; ---------------------------------------------------------------------------
; menu.asm - menu bar, dropdowns, About box (milestone 4)
;
; Mouse: click a title to open its menu, click an item to choose it, click
; elsewhere to close. Keyboard: OPTION opens the menus; arrows move (with or
; without Ctrl), Return chooses, the highlighted letter chooses, Esc closes.
; A dropdown saves the screen under it and puts it back when it closes.
; Items for later milestones are shown dimmed.
;
; Menu data (menudata.asm, generated): menus = per title col, len, a(title),
; a(menu). Menu = count, inner width, item addresses. Item = flags (1 on,
; 2 shows its state), hotkey, a(label), a(shortcut or 0), a(action), and for
; a state item a(variable), a(text when it is not 0), a(text when it is 0):
; " On" / " Off", or the choice itself (Printer codes: Atari / Epson).
; ---------------------------------------------------------------------------

IT_ON    = 1
IT_STATE = 2

; draw_menubar: titles, first letter highlighted; the open one inverted
.proc draw_menubar
        jsr menu_ov
        lda #SCR_BANK
        jsr vbxe_bank
        lda #ATTR_MENU
        sta CUR_ATTR
        ldx #ROW_MENU
        lda #0
        jsr scr_fill_row
        lda #0
        sta i
lp      lda i
        cmp #NMENU
        beq done
        jsr menu_rec            ; X = record offset
        lda menus,x
        sta CUR_COL
        lda menus+2,x
        sta SRC
        lda menus+3,x
        sta SRC+1
        lda i
        cmp menu_open
        bne norm
        lda menus,x             ; open: whole title, one space either side
        sec
        sbc #1
        sta CUR_COL
        lda #ATTR_MENUSEL
        sta CUR_ATTR
        lda #0
        jsr scr_char
        ldx SRC
        lda SRC+1
        jsr scr_print
        lda #0
        jsr scr_char
        lda #ATTR_MENU
        sta CUR_ATTR
        jmp nx
norm    ldy #0
        lda (SRC),y
        ldy #ATTR_MENUKEY
        sty CUR_ATTR
        jsr scr_char
        lda #ATTR_MENU
        sta CUR_ATTR
        lda SRC
        clc
        adc #1
        tax
        lda SRC+1
        adc #0
        jsr scr_print
nx      inc i
        jmp lp
done    lda #70
        sta CUR_COL
        ldx #<s_title
        lda #>s_title
        jmp scr_print
i       dta 0
.endp

; menu_rec: A = menu index -> X = offset of its record in menus (6 bytes each)
.proc menu_rec
        sta t
        asl @
        clc
        adc t
        asl @
        tax
        rts
t       dta 0
.endp

; menu_open_idx: open menu A with item menu_sel highlighted ($FF = none)
.proc menu_open_idx
        jsr menu_ov
        sta menu_open
        sta last_menu
        jsr menu_rec
        lda menus+4,x
        sta MP
        lda menus+5,x
        sta MP+1
        lda menus,x
        sta tcol
        ldy #0
        lda (MP),y
        sta mcount
        iny
        lda (MP),y
        sta minner
        clc
        adc #2
        sta rw
        lda tcol                ; box starts under the title, kept on screen
        sec
        sbc #1
        sta rx
        clc
        adc rw
        cmp #SCR_COLS+1
        bcc ok
        lda #SCR_COLS
        sec
        sbc rw
        sta rx
ok      lda #ROW_MENU+1
        sta ry
        lda mcount
        clc
        adc #2
        sta rh
        jsr rect_save
        jsr draw_menubar
        lda #ATTR_MENU
        sta CUR_ATTR
        jsr box
        jmp menu_items
tcol    dta 0
.endp

; menu_close: put back the screen under the dropdown
.proc menu_close
        lda menu_open
        bmi x
        jsr rect_restore
        lda #$FF
        sta menu_open
        jmp draw_menubar
x       rts
.endp

; menu_items: draw every item of the open menu
.proc menu_items
        lda #0
        sta j
lp      lda j
        cmp mcount
        beq done
        jsr menu_item
        inc j
        jmp lp
done    rts
j       dta 0
.endp

; item_ptr: A = item number -> IP -> item record
.proc item_ptr
        asl @
        clc
        adc #2
        tay
        lda (MP),y
        sta IP
        iny
        lda (MP),y
        sta IP+1
        rts
.endp

; menu_item: draw item menu_items.j
.proc menu_item
        lda menu_items.j
        jsr item_ptr
        lda menu_items.j
        clc
        adc ry
        adc #1
        sta CUR_ROW
        ldy #0
        lda (IP),y
        sta flags
        ldx #ATTR_MENU          ; colour: selected, normal or dimmed
        and #IT_ON
        bne c1
        ldx #ATTR_MENUDIM
c1      lda menu_items.j
        cmp menu_sel
        bne c2
        ldx #ATTR_MENUSEL
c2      stx CUR_ATTR
        lda rx                  ; blank the inside of the row
        clc
        adc #1
        sta CUR_COL
        ldx minner
bl      stx t
        lda #0
        jsr scr_char
        ldx t
        dex
        bne bl
        lda rx                  ; label, hotkey letter highlighted
        clc
        adc #2
        sta CUR_COL
        ldy #1
        lda (IP),y
        jsr ascii_int
        sta hk
        ora #$40                ; the same letter in lower case
        sta hk2
        lda #0
        sta hkdone
        ldy #2
        lda (IP),y
        sta SRC
        iny
        lda (IP),y
        sta SRC+1
        lda CUR_ATTR
        sta base
lab     ldy #0
        lda (SRC),y
        cmp #$FF
        beq labd
        pha
        lda base
        sta CUR_ATTR
        lda hkdone
        bne lc
        pla
        pha
        cmp hk
        beq hkm
        cmp hk2
        bne lc
hkm     inc hkdone
        lda base
        cmp #ATTR_MENU
        bne lc
        lda #ATTR_MENUKEY
        sta CUR_ATTR
lc      pla
        jsr scr_char
        inc SRC
        bne lab
        inc SRC+1
        bne lab
labd    lda base
        sta CUR_ATTR
        lda flags
        and #IT_STATE
        beq sc
        ldy #8                  ; the item's text for its state variable
        lda (IP),y
        sta SRC
        iny
        lda (IP),y
        sta SRC+1
        ldy #0
        lda (SRC),y
        cmp #1                  ; C set: not 0, the text at 10; else at 12
        ldy #11
        bcs st0
        ldy #13
st0     lda (IP),y
        pha
        dey
        lda (IP),y
        tax
        pla
st      jsr scr_print
sc      ldy #5                  ; shortcut, right-aligned
        lda (IP),y
        beq done
        sta SRC+1
        dey
        lda (IP),y
        sta SRC
        ldy #0
ln      lda (SRC),y
        cmp #$FF
        beq lnd
        iny
        bne ln
lnd     sty t
        lda rx
        clc
        adc minner
        sec
        sbc t
        sta CUR_COL
        ldx SRC
        lda SRC+1
        jsr scr_print
done    rts
flags   dta 0
t       dta 0
hk      dta 0
hk2     dta 0
hkdone  dta 0
base    dta 0
.endp

; menu_exec: choose item A of the open menu
.proc menu_exec
        jsr item_ptr
        ldy #0
        lda (IP),y
        sta flags
        ldy #6
        lda (IP),y
        sta act_vec
        iny
        lda (IP),y
        sta act_vec+1
        jsr menu_close
        lda flags
        and #IT_ON
        bne go
        jmp act_none
go      jmp (act_vec)
flags   dta 0
.endp
act_vec dta a(0)

; menu_key: key code A while a menu is open
.proc menu_key
        jsr menu_ov
        sta k
        ldx #nmk-1
f       cmp mktab,x
        beq hit
        dex
        bpl f
        lda k                   ; a letter: the item with that hotkey
        jsr key_ascii
        bcs x
        and #$DF                ; upper case
        sta k
        lda #0
        sta j
hl      lda j
        cmp mcount
        beq x
        jsr item_ptr
        ldy #1
        lda (IP),y
        cmp k
        beq hx
        inc j
        jmp hl
hx      lda j
        jmp menu_exec
x       rts
hit     lda mkact,x
        beq left
        cmp #1
        beq right
        cmp #2
        beq up
        cmp #3
        beq down
        cmp #4
        beq ret
        jmp menu_close          ; Esc
ret     lda menu_sel
        bmi x
        jmp menu_exec
up      lda menu_sel
        beq x
        bmi d0
        dec menu_sel
        jmp menu_items
down    lda menu_sel
        bmi d0
        clc
        adc #1
        cmp mcount
        bcs x
        sta menu_sel
        jmp menu_items
d0      lda #0
        sta menu_sel
        jmp menu_items
left    lda menu_open
        bne l1
        lda #NMENU
l1      sec
        sbc #1
        jmp switch
right   lda menu_open
        clc
        adc #1
        cmp #NMENU
        bcc switch
        lda #0
switch  pha
        jsr menu_close
        lda #0
        sta menu_sel
        pla
        jmp menu_open_idx
k       dta 0
j       dta 0
.endp
mktab   dta $06, $86, $07, $87, $0E, $8E, $0F, $8F, $0C, $1C
nmk     = * - mktab
mkact   dta 0, 0, 1, 1, 2, 2, 3, 3, 4, 5

; menu_option: OPTION key - open the menus, or close them
.proc menu_option
        lda menu_open
        bmi op
        jmp menu_close
op      lda editing
        bne x
        lda #0
        sta menu_sel
        lda last_menu
        jmp menu_open_idx
x       rts
.endp
last_menu dta 0

; bar_hit: menu title under the pointer -> A (or $FF)
.proc bar_hit
        jsr menu_ov
        lda #0
        sta i
lp      lda i
        cmp #NMENU
        beq no
        jsr menu_rec
        lda menus,x
        sec
        sbc #1
        cmp mx
        beq c2
        bcs nx
c2      lda menus,x
        clc
        adc menus+1,x
        cmp mx
        bcc nx
        lda i
        rts
nx      inc i
        jmp lp
no      lda #$FF
        rts
i       dta 0
.endp

; menu_mouse: pointer moved or button changed while a menu is open
.proc menu_mouse
        lda my
        bne items
        jsr bar_hit             ; on the bar
        bmi x
        cmp menu_open
        beq same
        sta last_menu           ; another title: switch to it
        pha
        jsr menu_close
        lda #$FF
        sta menu_sel
        pla
        jmp menu_open_idx
same    lda m_down
        beq x
        jmp menu_close          ; click on the open title: close
items   lda mx                  ; inside the box, on an item row?
        cmp rx
        bcc out
        sec
        sbc rx
        cmp rw
        bcs out
        lda my
        sec
        sbc ry
        sbc #1
        bcc out
        cmp mcount
        bcs out
        cmp menu_sel
        beq same2
        sta menu_sel
        jsr menu_items
same2   lda m_up                ; release on an item chooses it
        beq x
        lda menu_sel
        jmp menu_exec
out     lda m_down              ; click outside: close
        beq unsel
        jmp menu_close
unsel   lda menu_sel
        bmi x
        lda #$FF
        sta menu_sel
        jmp menu_items
x       rts
.endp

; ---------------------------------------------------------------------------
; actions
act_quit                        ; (Esc on the sheet, File > Quit)
        lda dirty               ; unsaved: Save / Quit / Cancel
        bne uns
        lda #<s_q1              ; saved: Quit? Yes / No
        sta cq1
        lda #>s_q1
        sta cq1+1
        lda #<s_q3
        sta cq2
        lda #>s_q3
        sta cq2+1
        lda #33
        sta cq1c
        lda #30
        sta cq2c
        jsr confirm_quit
        bcc aq
aqy     lda #1
        sta quit_flag
aq      rts
uns     jsr menu_ov             ; (the box is in the menu overlay)
        jsr quit3
        beq aq                  ; 0 Cancel
        cmp #2
        bne aqy                 ; 1 Quit without saving
        jsr act_save            ; 2 Save, then quit if it was saved
        lda dirty
        beq aqy
        rts
act_edit
        jmp edit_cell
act_erase
        jmp erase_cell
act_click
        lda click_on
        eor #1
        sta click_on
        rts
; Global menu: recalculation
act_recalc                      ; Recalc now (also START)
        jsr recalc
        jsr view_draw
        jmp draw_status
act_force                       ; including protected values
        lda #1
        sta force
        jsr recalc
        lda #0
        sta force
        jsr view_draw
        jmp draw_status
act_auto                        ; automatic / manual
        lda auto_on
        eor #1
        sta auto_on
        beq ad
        jmp act_recalc
ad      jmp draw_status
act_rows                        ; by rows / by columns
        lda by_rows
        eor #1
        sta by_rows
        lda auto_on
        beq ad
        jmp act_recalc
act_none
        ldx #<s_notyet
        lda #>s_notyet
        jmp status_msg

s_notyet dta d'Not available yet',$FF

; ---------------------------------------------------------------------------
; confirm_quit: "Quit to DOS?" with Yes / No. C set = yes. No is the default,
; so Return after an accidental Esc is safe. Y / N, Return, Esc, arrows, click.
.proc confirm_quit
        lda #20
        sta rx
        lda #8
        sta ry
        lda #40
        sta rw
        lda #7
        sta rh
        jsr rect_save
        lda #ATTR_MENU
        sta CUR_ATTR
        jsr box
        lda #9
        sta CUR_ROW
        lda #33
        sta CUR_COL
        lda cq1c                ; (the column was set before)
        sta CUR_COL
        ldx cq1
        lda cq1+1
        jsr scr_print
        lda #10
        sta CUR_ROW
        lda cq2c
        sta CUR_COL
        ldx cq2
        lda cq2+1
        jsr scr_print
        lda #1                  ; No
        sta csel
        jsr btns
        jsr ptr_show
lp      jsr mouse_poll
        lda m_moved
        beq b
        jsr ptr_hide
        jsr ptr_show
b       lda m_down
        beq k
        lda my
        cmp #12
        bne k
        lda mx
        cmp #31
        bcc k
        cmp #36
        bcc yes
        cmp #43
        bcc k
        cmp #47
        bcc no
k       lda kq_n                ; (a / command answers it)
        bne kq
        lda CH
        cmp #$FF
        beq lp
kq      jsr getkey
        and #$BF                ; Shift does not matter
        cmp #$2B                ; Y
        beq yes
        cmp #$23                ; N
        beq no
        cmp #$1C                ; Esc
        beq no
        cmp #$0C                ; Return: the highlighted button
        bne sw
        lda csel
        beq yes
        bne no
sw      lda csel                ; anything else: other button
        eor #1
        sta csel
        jsr ptr_hide
        jsr btns
        jsr ptr_show
        jmp lp
yes     sec
        bcs done
no      clc
done    php
        jsr ptr_hide
        jsr rect_restore
        plp
        rts
csel    dta 0
.endp

; btns: the Yes / No buttons, the chosen one highlighted
.proc btns
        lda #12
        sta CUR_ROW
        lda #31
        sta CUR_COL
        ldx #ATTR_MENUSEL
        lda confirm_quit.csel
        beq y
        ldx #ATTR_HEAD
y       stx CUR_ATTR
        ldx #<s_yes
        lda #>s_yes
        jsr scr_print
        lda #43
        sta CUR_COL
        ldx #ATTR_MENUSEL
        lda confirm_quit.csel
        bne n
        ldx #ATTR_HEAD
n       stx CUR_ATTR
        ldx #<s_no
        lda #>s_no
        jsr scr_print
        lda #ATTR_MENU
        sta CUR_ATTR
        rts
.endp

cq1     dta a(s_q1)
cq2     dta a(s_q2)
cq1c    dta 33
cq2c    dta 28
s_q1    dta d'Quit to DOS?',$FF
s_q2    dta d'Your sheet is not saved.',$FF
s_q3    dta d'Your sheet is saved.',$FF
s_yes   dta d' ',$FE,d'Yes ',$FF
s_no    dta d' ',$FE,d'No ',$FF

; ---------------------------------------------------------------------------
; box: frame and blank interior at rx, ry, rw x rh in CUR_ATTR
.proc box
        lda ry
        sta CUR_ROW
        lda #0
        sta r
row     lda rx
        sta CUR_COL
        ldx #$51                ; corner / side characters (internal codes)
        ldy #$45
        lda #$52
        sta mid
        lda r
        beq go
        ldx #$7C
        ldy #$7C
        lda #0
        sta mid
        lda r
        clc
        adc #1
        cmp rh
        bne go
        ldx #$5A
        ldy #$43
        lda #$52
        sta mid
go      sty rch
        txa
        jsr scr_char
        ldx rw
        dex
        dex
m       stx t
        lda mid
        jsr scr_char
        ldx t
        dex
        bne m
        lda rch
        jsr scr_char
        inc CUR_ROW
        inc r
        lda r
        cmp rh
        bne row
        rts
r       dta 0
mid     dta 0
rch     dta 0
t       dta 0
.endp

; rect_save / rect_restore: copy the screen rectangle rx, ry, rw x rh to and
; from savebuf (attributes included)
.proc rect_save
        lda #0
        sta dir
        jmp rect_copy
.endp
.proc rect_restore
        lda #1
        sta dir
        jmp rect_copy
.endp
.proc rect_copy
        lda #SCR_BANK
        jsr vbxe_bank
        lda #<savebuf
        sta SV
        lda #>savebuf
        sta SV+1
        lda rw
        asl @
        sta bytes
        lda ry
        sta r
row     ldx r
        lda rx
        asl @
        clc
        adc rowlo,x
        sta PTR
        lda rowhi,x
        adc #0
        sta PTR+1
        ldy #0
cp      lda dir
        bne back
        lda (PTR),y
        sta (SV),y
        jmp n
back    lda (SV),y
        sta (PTR),y
n       iny
        cpy bytes
        bne cp
        lda SV
        clc
        adc bytes
        sta SV
        bcc s1
        inc SV+1
s1      inc r
        lda ry
        clc
        adc rh
        cmp r
        bne row
        rts
r       dta 0
bytes   dta 0
.endp
dir     dta 0

menu_open dta $FF               ; open menu, $FF = none
menu_sel  dta $FF               ; highlighted item, $FF = none
mcount  dta 0
minner  dta 0
rx      dta 0
ry      dta 0
rw      dta 0
rh      dta 0
quit_flag dta 0


savebuf .ds 1024
