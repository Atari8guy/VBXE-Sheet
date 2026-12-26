; ---------------------------------------------------------------------------
; about.asm - Help > About, kept in the menu overlay with the menu data
; ---------------------------------------------------------------------------

; act_about: a box with the version, until a key or click
.proc act_about
        lda #17
        sta rx
        lda #6
        sta ry
        lda #46
        sta rw
        lda #10
        sta rh
        jsr rect_save
        lda #ATTR_MENU
        sta CUR_ATTR
        jsr box
        ldx #0
ln      stx t
        lda about_tab,x
        beq wait
        sta CUR_ROW
        lda about_tab+1,x
        sta CUR_COL
        lda about_tab+3,x
        pha
        lda about_tab+2,x
        tax
        pla
        jsr scr_print
        ldx t
        inx
        inx
        inx
        inx
        bne ln
wait    lda #12                 ; free memory on its own line
        sta CUR_ROW
        lda #35
        sta CUR_COL
        ldx #<s_free
        lda #>s_free
        jsr scr_print
        lda free_k
        sta NUM
        lda free_k+1
        sta NUM+1
        ldx #0
        jsr scr_numw
        lda #$2B                ; 'K'
        jsr scr_char
        jsr ptr_show
w1      jsr mouse_poll
        lda m_moved
        beq w2
        jsr ptr_hide
        jsr ptr_show
w2      lda m_down
        bne done
        lda CH
        cmp #$FF
        beq w1
        lda #$FF
        sta CH
done    jsr ptr_hide
        jmp rect_restore
t       dta 0
.endp

about_tab                       ; row, column (centred on column 40), text
        dta 7, 28, a(s_ab1)
        dta 8, 25, a(s_ab2)
        dta 10, 22, a(s_ab3)
        dta 14, 30, a(s_ab4)
        dta 0
s_ab1   dta d'VBXE Sheet  Version 1.0.1',$FF
s_ab2   dta d'80-column spreadsheet for VBXE',$FF
s_ab3   dta d'Reads and writes SynCalc worksheets',$FF
s_ab4   dta d'Press a key or click',$FF

; ---------------------------------------------------------------------------
; quit3: Quit with unsaved changes: Save / Quit / Cancel.
; A = 0 Cancel, 1 Quit without saving, 2 Save first (Z set for Cancel)
.proc quit3
        lda #18
        sta rx
        lda #8
        sta ry
        lda #44
        sta rw
        lda #7
        sta rh
        jsr rect_save
        lda #ATTR_MENU
        sta CUR_ATTR
        jsr box
        lda #9
        sta CUR_ROW
        lda #34
        sta CUR_COL
        ldx #<s_q1
        lda #>s_q1
        jsr scr_print
        lda #10
        sta CUR_ROW
        lda #28
        sta CUR_COL
        ldx #<s_q2
        lda #>s_q2
        jsr scr_print
        lda #2                  ; Cancel to start with (the safe one)
        sta sel
        jsr draw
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
        ldx #2                  ; which button?
h       lda mx
        cmp bx,x
        bcc hn
        sec
        sbc bx,x
        cmp bw,x
        bcc pick
hn      dex
        bpl h
k       lda CH
        cmp #$FF
        beq lp
        jsr getkey
        and #$BF                ; Shift does not matter
        ldx #0
        cmp #$3E                ; S
        beq pick
        inx
        cmp #$2F                ; Q
        beq pick
        ldx #2
        cmp #$12                ; C
        beq pick
        cmp #$1C                ; Esc
        beq pick
        ldx sel
        cmp #$0C                ; Return: the highlighted one
        beq pick
        inx                     ; anything else: the next one
        cpx #3
        bcc nx
        ldx #0
nx      stx sel
        jsr ptr_hide
        jsr draw
        jsr ptr_show
        jmp lp
pick    lda res,x
        pha
        jsr ptr_hide
        jsr rect_restore
        pla
        rts
draw    ldx #0
d       stx i
        lda #12
        sta CUR_ROW
        lda bx,x
        sta CUR_COL
        lda #ATTR_HEAD
        cpx sel
        bne d1
        lda #ATTR_MENUSEL
d1      sta CUR_ATTR
        lda bl,x
        pha
        lda bh,x
        tay
        pla
        tax
        tya
        jsr scr_print
        ldx i
        inx
        cpx #3
        bne d
        lda #ATTR_MENU
        sta CUR_ATTR
        rts
sel     dta 0
i       dta 0
bx      dta 24, 35, 46          ; the buttons: columns, widths
bw      dta 6, 6, 8
bl      dta <s_sv, <s_qt, <s_cn
bh      dta >s_sv, >s_qt, >s_cn
res     dta 2, 1, 0
.endp
s_sv    dta d' ',$FE,d'Save ',$FF
s_qt    dta d' ',$FE,d'Quit ',$FF
s_cn    dta d' ',$FE,d'Cancel ',$FF
