; ---------------------------------------------------------------------------
; render.asm - drawing cell contents into the sheet window (milestone 3)
; ---------------------------------------------------------------------------

; ascii_int: ATASCII in A -> internal (screen) code in A
.proc ascii_int
        pha
        and #$80
        sta hi
        pla
        and #$7F
        cmp #$20
        bcs a1
        adc #$40                ; $00-$1F -> $40-$5F
        jmp done
a1      cmp #$60
        bcs done                ; $60-$7F unchanged
        sec
        sbc #$20                ; $20-$5F -> $00-$3F
done    ora hi
        rts
hi      dta 0
.endp

; draw_row_cells: draw the contents of sheet row rc_r on screen row CUR_ROW
; (the row is already blank)
.proc draw_row_cells
        lda CUR_ROW
        sta srow
        ldx #0
lp      cpx vis_n
        bne go
        rts
go      stx ci
        lda vis_c,x
        sta st_c
        lda rc_r
        sta st_r
        jsr cell_get
        bcs next
        lda cellbuf
        and #$C0
        cmp #$40
        beq label
        cmp #$80
        bne next
        jsr draw_number
        jmp next
label   jsr draw_label
next    ldx ci
        inx
        bne lp
srow    dta 0
.endp
ci      dta 0                   ; index of the visible column being drawn

; just_x: A = text length, cell width in cw, screen x in cx -> CUR_COL by
; f2: justify, kept the margin (f2 bits 2-0) away from the side it is
; justified to (centring ignores it). A text too long for the margin keeps
; as much of it as fits.
.proc just_x
        sta tl
        lda cellbuf+2
        and #$07
        sta mg
        lda tl                  ; margin + text must fit in the cell
        clc
        adc mg
        cmp cw
        bcc m_ok
        beq m_ok
        lda cw
        sec
        sbc tl
        bcs m1
        lda #0
m1      sta mg
m_ok    lda cellbuf+2
        and #$C0
        beq right
        cmp #$40
        beq left
        lda cw                  ; centre
        sec
        sbc tl
        bcs cn
        lda #0
cn      lsr @
        clc
        adc cx
        sta CUR_COL
        rts
left    lda cx
        clc
        adc mg
        sta CUR_COL
        rts
right   lda cx
        clc
        adc cw
        sec
        sbc tl
        sec
        sbc mg
        sta CUR_COL
        rts
tl      dta 0
mg      dta 0
.endp

; cell_geom: cx, cw for visible column ci
.proc cell_geom
        ldx ci
        lda vis_x,x
        sta cx
        lda vis_w,x
        sta cw
        lda draw_row_cells.srow
        sta CUR_ROW
        lda #ATTR_CELL
        sta CUR_ATTR
        rts
.endp
cx      dta 0
cw      dta 0

; draw_number: formatted value, or '>' across the cell if it does not fit
.proc draw_number
        lda cellbuf+2           ; an error: E across the cell, as SynCalc shows it
        and #$20
        beq ok
        jsr bad_ref             ; (??? if it refers to a deleted row or column)
        jsr cell_geom
        lda #$25                ; internal 'E'
        bcc e
        lda #$1F                ; internal '?'
e       sta fill
        jmp fl
ok      jsr fmt_val
        jsr cell_geom
        lda cellbuf+2           ; room: the cell less its margin
        and #$07
        sta t
        lda cw
        sec
        sbc t
        bcc big
        sta t
        lda nlen
        cmp #$FF
        beq big
        cmp t
        beq fits
        bcs big
fits    jsr just_x
        ldx #0
p       cpx nlen
        beq done
        stx t
        lda nbuf,x
        jsr scr_char
        ldx t
        inx
        bne p
done    rts
big     lda #$1E                ; internal '>'
        sta fill
fl      lda cx                  ; a space, then the rest of the cell, as
        sta CUR_COL             ; SynCalc draws it (" >>>>>>>>")
        ldx cw
        dex
        beq one
        inc CUR_COL
        bne b
one     inx
b       stx t
        lda fill
        jsr scr_char
        ldx t
        dex
        bne b
        rts
t       dta 0
fill    dta 0
.endp

; bad_ref: does the formula in cellbuf, at (st_c, st_r), refer to a cell off
; the sheet (what deleting a row or column leaves)? C set = yes
.proc bad_ref
        lda cellbuf+3
        and #$7F
        sta n
        ldx #0
lp      cpx n
        bcs no
        lda cellbuf+REC_HDR,x
        bne n1
        txa
        clc
        adc #7
        tax
        bne lp
n1      cmp #TK_REL
        bne n2
        lda st_r
        clc
        adc cellbuf+REC_HDR+1,x
        cmp #SHEET_ROWN
        bcs yes
        lda st_c
        clc
        adc cellbuf+REC_HDR+2,x
        bmi yes                 ; (128 and over: off the sheet)
        bpl n3
n2      cmp #TK_ABS
        bne n4
        lda cellbuf+REC_HDR+1,x
        cmp #SHEET_ROWN
        bcs yes
        lda cellbuf+REC_HDR+2,x
        bmi yes
n3      inx
        inx
n4      inx
        bne lp
no      clc
        rts
yes     sec
        rts
n       dta 0
.endp

; draw_label: justified text; a label longer than its cell runs on into
; empty cells to the right (SynCalc's overflow mode)
.proc draw_label
        jsr cell_geom
        lda cellbuf+3
        and #$7F
        sta tl
        cmp cw
        beq fits
        bcs long
fits    jsr just_x
        lda tl
        sta room
        jmp print
long    lda cellbuf+2           ; marked to overflow? if not, cut at the cell:
        and #$10                ; SynCalc shows the end of a right-justified
        bne over                ; label, the middle of a centred one
        lda cx
        sta CUR_COL
        lda cw
        sta room
        lda tl
        sec
        sbc cw
        tax
        lda cellbuf+2
        and #$C0
        beq rj
        cmp #$40
        beq print
        txa
        lsr @
        tax
rj      stx lo
        jmp print
over    lda cx                  ; room = this cell + empty cells to the right
        sta CUR_COL
        lda cw
        sta room
        ldx ci
nx      inx
        cpx vis_n
        bcs pr
        stx ox
        lda vis_c-1,x           ; only into the next column of the sheet
        clc
        adc #1
        cmp vis_c,x
        bne pr
        sta st_c
        jsr cell_exists
        bne pr
        ldx ox
        lda vis_w,x
        clc
        adc room
        sta room
        jmp nx
pr      lda room                ; print min(tl, room) characters
        cmp tl
        bcc print
        lda tl
        sta room
print   ldx #0
p       cpx room
        beq done
        stx t
        txa
        clc
        adc lo
        tay
        lda cellbuf+REC_HDR,y
        jsr ascii_int
        jsr scr_char
        ldx t
        inx
        bne p
done    lda #0
        sta lo
        rts
lo      dta 0                   ; first character shown
tl      dta 0
room    dta 0
ox      dta 0
t       dta 0
.endp

nbuf    .ds 40                  ; formatted number (internal codes)
nlen    dta 0

        icl 'numfmt.asm'
