; ---------------------------------------------------------------------------
; filedata.asm - the file dialogs, messages and state (milestone 6), kept
; below $8000; the load and save code itself is in file.asm at $9000
; ---------------------------------------------------------------------------

; parse_cell: ibuf as a cell address -> rd_col, rd_row. C set = not one
.proc parse_cell
        ldx ilen
        lda #$9B
        sta ebuf,x
c       dex
        bmi go
        lda ibuf,x
        sta ebuf,x
        jmp c
go      lda ilen
        sta elen
        lda #0
        sta ti
        jsr read_word
        jsr word_col
        bcs x
        jsr read_row
        bcs x
        lda ti
        cmp elen
        bne bad
        clc
x       rts
bad     sec
        rts
.endp

; ask: a box with the prompt at ask_p and a line to type in (ibuf, ilen).
; C clear = Return, C set = Esc
.proc ask
        lda #12
        sta rx
        lda #9
        sta ry
        lda #56
        sta rw
        lda #5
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
dr      jsr fld
lp      jsr getkey
        cmp #$0C
        beq ret
        cmp #$1C
        beq esc
        cmp #$34
        beq bs
        cmp #$76
        beq clr
        jsr key_ascii
        bcs lp
        jsr upper
        ldx ilen
        cpx #ILEN_MAX
        bcs lp
        sta ibuf,x
        inc ilen
        bne dr
bs      lda ilen
        beq lp
        dec ilen
        jmp dr
clr     lda #0
        sta ilen
        beq dr
ret     clc
        bcc done
esc     sec
done    php
        jsr rect_restore
        plp
        rts
.endp
ILEN_MAX = 40

; fld: the line being typed, with a cursor after it
.proc fld
        lda #11
        sta CUR_ROW
        lda #14
        sta CUR_COL
        lda #ATTR_ENTRY
        sta CUR_ATTR
        ldx #0
lp      stx t
        cpx ilen
        bcs sp
        lda ibuf,x
        jsr ascii_int
        jmp pr
sp      lda #0
        cpx ilen
        bne pr
        lda #$80                ; the cursor: an inverse space
pr      jsr scr_char
        ldx t
        inx
        cpx #ILEN_MAX+1
        bne lp
        lda #ATTR_MENU
        sta CUR_ATTR
        rts
t       dta 0
.endp

; with_note / with_name: a message on the status line followed by the file
; name; with_note shows it plainly, with_name too (no beep: all went well)
with_note
with_name
        stx SRC
        sta SRC+1
        lda #SCR_BANK
        jsr vbxe_bank
        lda #ATTR_STATUS
        sta CUR_ATTR
        lda #ROW_STATUS
        sta CUR_ROW
        lda #1
        sta CUR_COL
        ldx #42
wn1     stx wn_t
        lda #0
        jsr scr_char
        ldx wn_t
        dex
        bne wn1
        lda #1
        sta CUR_COL
        ldx SRC
        lda SRC+1
        jsr scr_print
        ldx #0
wn2     stx wn_t
        lda fname,x
        cmp #$9B
        beq wn3
        jsr ascii_int
        jsr scr_char
        ldx wn_t
        inx
        cpx #40
        bne wn2
wn3     lda #1
        sta msg_on
        rts
wn_t    dta 0

; set_own: X = column whose width was changed -> its bit in colown
.proc set_own
        lda #1
        sta dirty
        txa
        and #7
        tay
        txa
        lsr @
        lsr @
        lsr @
        tax
        lda colown,x
        ora bits,y
        sta colown,x
        rts
.endp
bits    dta 1, 2, 4, 8, 16, 32, 64, 128

; --- state ---------------------------------------------------------------
fname   .ds 96                  ; D1:PATH>NAME.SC + EOL (rename: ,NEW.SC), for CIO
fn_txt  .ds ILEN_MAX            ; what was typed last time
fn_len  dta 0
ibuf    .ds ILEN_MAX
ilen    dta 0
ask_p   dta a(0)
colown  .ds 16                  ; columns with their own width (file header)
gwid    dta DEF_COLW            ; global column width (Global > Width, milestone 7)
unk99   dta 0                   ; header byte $99, kept as loaded

s_badcell dta d'Not a cell address',$FF
