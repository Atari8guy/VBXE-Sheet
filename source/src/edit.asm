; ---------------------------------------------------------------------------
; edit.asm - entering and editing labels and numbers (milestone 3)
;
; Like SynCalc: typing a letter (or most symbols) starts a label, a digit or
; . + - @ starts a value, and " starts a label without storing the quote.
; Return on a filled cell edits it. Values are parsed with the OS floating
; point package and stored as SynCalc tokens (00 + BCD, or 19 00 + BCD for a
; negative number, as SynCalc itself does).
; ---------------------------------------------------------------------------

AFP     = $D800                 ; ASCII -> FR0
FASC    = $D8E6                 ; FR0 -> ASCII at (INBUFF)
FR0     = $D4
CIX     = $F2
INBUFF  = $F3
SHFLOK  = $02BE

EDIT_X  = 8                     ; first screen column of the edit text
EDIT_W  = SCR_COLS - EDIT_X - 1
MAX_LABEL = 127
MAX_VALUE = 120                 ; a formula can be long

; key_ascii: key code A -> ATASCII in A, C clear; C set if not printable
.proc key_ascii
        tax
        bmi no                  ; Ctrl combinations are commands
        and #$3F
        tay
        txa
        and #$40
        bne sh
        lda kt_lo,y
        cmp #$FF
        beq no
        cmp #'a'
        bcc ok
        cmp #'z'+1
        bcs ok
        ldx caps
        beq ok
        and #$DF                ; caps lock: upper case
ok      clc
        rts
sh      lda kt_sh,y
        cmp #$FF
        beq no
        clc
        rts
no      sec
        rts
.endp

caps    dta 0

; caps_init: start with the OS caps state (upper case after power-on)
.proc caps_init
        lda SHFLOK
        beq c0
        lda #1
c0      sta caps
        rts
.endp

; key_caps: handle the Caps key. C set = it was a caps key
.proc key_caps
        cmp #$3C                ; Caps: toggle
        bne c1
        lda caps
        eor #1
        sta caps
        sec
        rts
c1      cmp #$7C                ; Shift+Caps: upper case
        bne c2
        lda #1
        sta caps
        sec
        rts
c2      cmp #$BC                ; Ctrl+Caps: ignore
        beq y
        clc
        rts
y       sec
        rts
.endp

; edit_new: start a new entry with ATASCII character A
.proc edit_new
        sta ebuf
        lda #1
        sta elen
        sta epos
        sta editing
        lda #0
        sta escr
        lda #1                  ; a new number or formula starts in point mode
        sta pmode
        jsr ent_set
        lda #$FF                ; unknown: set_mode will decide and show it
        sta emode
        jmp draw_edit
.endp

; set_mode: the first character decides label or value, as the entry is typed:
; " -> label (the quote is dropped when stored), a digit or . + - @ -> value,
; anything else -> label. Updates the status line when the mode changes.
.proc set_mode
        lda elen
        beq keep                ; empty: keep the last mode
        lda ebuf
        ldx #0
        cmp #'"'
        beq s
        ldy #nvstart-1
v       cmp vstart,y
        beq val
        dey
        bpl v
        bmi s
val     ldx #1
s       cpx emode
        beq keep
        stx emode
        jmp mode_word
keep    rts
.endp
vstart  dta c'0123456789.+-@([' ; these start a value entry
nvstart = * - vstart

; edit_cell: Return on the current cell: edit what is there
.proc edit_cell
        lda cur_c
        sta st_c
        lda cur_r
        sta st_r
        jsr cell_get
        bcc have
        rts                     ; empty cell: nothing to edit
have    jsr cell_text           ; ebuf/elen from cellbuf
        lda cellbuf
        and #$C0
        cmp #$40
        bne m                   ; a value: as is
        lda elen
        beq m
        lda ebuf                ; a label starting like a value (or with ")
        cmp #'"'                ; is shown with a leading quote
        beq q
        ldx #nvstart-1
v       cmp vstart,x
        beq q
        dex
        bpl v
        bmi m
q       ldx elen
sh      lda ebuf-1,x
        sta ebuf,x
        dex
        bne sh
        lda #'"'
        sta ebuf
        inc elen
m       lda #0                  ; editing what is there: edit mode
        sta pmode
        jsr ent_set
        lda #$FF
        sta emode
        lda elen
        sta epos
        lda #0
        sta escr
        lda #1
        sta editing
        jmp draw_edit
.endp

; cell_text: the text of the cell in cellbuf -> ebuf, elen
; (label: its text; number or formula: from its tokens)
.proc cell_text
        lda cellbuf
        and #$C0
        cmp #$40
        bne num
        lda cellbuf+3
        and #$7F
        sta elen
        tax
        beq done
        dex
cp      lda cellbuf+REC_HDR,x
        sta ebuf,x
        dex
        bpl cp
done    rts
num     jmp detok             ; number or formula: text from its tokens
.endp

; edit_key: key code A while editing
.proc edit_key
        sta key
        jsr key_caps
        jcs redraw
        lda key
        ldx emode               ; a number or formula: the Atari key switches
        dex                     ; point / edit mode; in point mode Ctrl+arrows
        bne np                  ; point at cells
        cmp #$27
        jeq tog
        ldx pmode
        beq np
        ldx #3
pk      cmp ptkeys,x
        jeq point
        dex
        bpl pk
np      ldx pref_on             ; any other key ends a pointed reference
        beq go
        jsr pt_end
        lda key
go      ldx #nek-1
f       cmp ektab,x
        jeq hit
        dex
        bpl f
        lda key                 ; printable: insert at the edit cursor
        jsr key_ascii
        bcc ins
        lda key                 ; Shift+Esc: the escape character, and
        cmp #$5C                ; Ctrl+letter its control character (for
        beq esc                 ; printer codes in a label)
        tax
        bpl redraw
        and #$40
        bne redraw
        txa
        and #$3F
        tay
        lda kt_lo,y
        cmp #'a'
        bcc redraw
        cmp #'z'+1
        bcs redraw
        and #$1F
        bne ins
esc     lda #$1B
ins     sta ch
        ldx #MAX_LABEL
        lda emode
        beq lq
        ldx #MAX_VALUE
        bne lim
lq      lda elen
        beq lim
        lda ebuf
        cmp #'"'
        bne lim
        inx                     ; the quote is not stored
lim     cpx elen
        beq redraw              ; full
        bcc redraw
        ldx elen                ; make room
sh      cpx epos
        beq put
        lda ebuf-1,x
        sta ebuf,x
        dex
        jmp sh
put     lda ch
        sta ebuf,x
        inc elen
        inc epos
redraw  jmp draw_edit
point   txa
        jmp pt_key
tog     jsr pt_end
        lda pmode
        eor #1
        sta pmode
        jsr mode_word
        jmp draw_edit
hit     txa
        asl @
        tax
        lda ekjmp+1,x
        pha
        lda ekjmp,x
        pha
        rts
key     dta 0
ch      dta 0
.endp

ptkeys  dta $8E, $8F, $86, $87   ; Ctrl+up, down, left, right
ektab   dta $0C, $1C, $34, $B4, $86, $87, $76
nek     = * - ektab
ekjmp   dta a(edit_commit-1), a(edit_cancel-1), a(ek_bs-1), a(ek_del-1)
        dta a(ek_left-1), a(ek_right-1), a(ek_clear-1)

ek_bs   lda epos                ; Backspace: delete left of the cursor
        beq ekx
        dec epos
        jmp ek_del
ekx     jmp draw_edit

ek_del  ldx epos                ; Ctrl+Delete: delete at the cursor
        cpx elen
        bcs ekx
d1      inx
        cpx elen
        bcs d2
        lda ebuf,x
        sta ebuf-1,x
        jmp d1
d2      dec elen
        jmp draw_edit

ek_left lda epos
        beq ekx
        dec epos
        jmp draw_edit

ek_right lda epos
        cmp elen
        bcs ekx
        inc epos
        jmp draw_edit

ek_clear lda #0                 ; Shift+Clear: empty the entry
        sta elen
        sta epos
        sta escr
        jmp draw_edit

; edit_cancel: Esc - leave the cell as it was
.proc edit_cancel
        jsr pt_end
        lda #0
        sta editing
        jsr mode_word
        jmp draw_entry
.endp

; edit_commit: Return - store the entry, then move on like SynCalc does
.proc edit_commit
        jsr pt_end
        lda cur_c
        sta st_c
        lda cur_r
        sta st_r
        lda #0                  ; the cell's own format, kept for the new entry
        sta of_ok
        jsr cell_get
        bcs nf
        lda cellbuf+3           ; protected against entry (Format > Protect O)
        bpl np
        jsr edit_cancel
        ldx #<s_prot
        lda #>s_prot
        jmp status_msg
np      lda cellbuf+1
        and #$04
        sta of_ok
        ldx #2
of      lda cellbuf,x
        sta of0,x
        dex
        bpl of
nf      lda elen
        bne some
        jsr cell_erase          ; empty entry clears the cell
        jmp stored
some    lda emode
        bne value
        lda ebuf                ; drop a leading quote
        cmp #'"'
        bne nq
        ldx #0
sq      inx
        cpx elen
        bcs sqd
        lda ebuf,x
        sta ebuf-1,x
        jmp sq
sqd     dec elen
        bne nq
        jsr cell_erase          ; only a quote: clears the cell
        jmp stored
nq

        lda #$40                ; label: its format, text payload
        jsr new_fmt
        ldx cur_c               ; longer than its column: marked to overflow
        lda colw,x              ; (SynCalc's overflow text mode)
        cmp elen
        lda cellbuf+2
        and #$EF
        bcs ov
        ldy text_ovf            ; (Global > Text overflow off: never)
        beq ov
        ora #$10
ov      sta cellbuf+2
        lda elen
        sta cellbuf+3
        ldx #5
        lda #0
z       sta cellbuf+4,x
        dex
        bpl z
        ldx elen
        dex
lc      lda ebuf,x
        sta cellbuf+REC_HDR,x
        dex
        bpl lc
        jmp put

value   ldx elen                ; parse with the OS: must use the whole entry
        lda #$9B
        sta ebuf,x
up      dex                     ; the OS wants a capital E in 1e10
        bmi go
        lda ebuf,x
        cmp #'e'
        bne up
        lda #'E'
        sta ebuf,x
        bne up
go      lda lbl_on              ; Use labels: JAN_SALES -> B2 first
        beq go2
        jsr lbl_sub
        bcc go2
        rts                     ; (message shown; still editing)
go2     jsr tokenize            ; number or formula -> SynCalc tokens
        bcs bad
        lda cur_c
        sta ev_c
        lda cur_r
        sta ev_r
        jsr evaluate
        lda ev_err
        cmp #ERR_SYNTAX
        beq bad
        ldx #5                  ; value field = the result
v1      lda FR0,x
        sta cellbuf+4,x
        dex
        bpl v1
        lda #$80
        jsr new_fmt
        lda ev_err              ; a calculation error is kept, shown as E
        beq noerr
        lda cellbuf+2
        ora #$20
        sta cellbuf+2
        ldx #5
        lda #0
z1      sta cellbuf+4,x
        dex
        bpl z1
noerr   ldx tlen
        stx cellbuf+3
        dex
tc      lda tbuf,x
        sta cellbuf+REC_HDR,x
        dex
        bpl tc

put     lda cur_c               ; evaluating moved st_c/st_r: target again
        sta st_c
        lda cur_r
        sta st_r
        jsr cell_put
        bcc stored
        ldx #<s_full
        lda #>s_full
        jmp status_msg          ; stay in the editor
stored  lda #0
        sta editing
        jsr recalc_auto
        jsr advance
        jsr view_draw
        jmp draw_status

bad     ldx #<s_syntax
        lda #>s_syntax
        jmp status_msg          ; stay in the editor to fix it
.endp

; fmt_rest: f1, f2 from the global format
.proc fmt_rest
        lda gfmt+1
        and #$FB                ; not individually formatted
        sta cellbuf+1
        lda gfmt+2
        sta cellbuf+2
        rts
.endp

; new_fmt: cellbuf format for a new entry of type A: the cell's own format if
; it was individually formatted, otherwise the global one
.proc new_fmt
        sta t
        lda of_ok
        beq g
        lda of0
        and #$3F
        ora t
        sta cellbuf
        lda of1
        sta cellbuf+1
        lda of2
        and #$CF                ; not the error or overflow bits
        sta cellbuf+2
        rts
g       lda gfmt
        and #$3C
        ora t
        sta cellbuf
        jmp fmt_rest
t       dta 0
.endp
of_ok   dta 0
of0     dta 0
of1     dta 0
of2     dta 0
s_prot  dta d'That cell is protected',$FF

; erase1: erase (st_c, st_r) unless it is protected against entry
.proc erase1
        jsr cell_get
        bcs x
        lda cellbuf+3
        bmi x
        jmp cell_erase
x       rts
.endp

; advance: after an entry, move one cell in the last direction moved
.proc advance
        lda last_dir
        beq dn
        cmp #1
        beq up
        cmp #2
        beq lf
        lda cur_c               ; right
        cmp #SHEET_COLS-1
        bcs x
        inc cur_c
x       rts
dn      lda cur_r
        cmp #SHEET_ROWN-1
        bcs x
        inc cur_r
        rts
up      lda cur_r
        beq x
        dec cur_r
        rts
lf      lda cur_c
        beq x
        dec cur_c
        rts
.endp

last_dir dta 0                  ; 0 down, 1 up, 2 left, 3 right

; draw_edit: entry line while editing: address, text, cursor
.proc draw_edit
        jsr set_mode
        jsr entry_addr
        lda epos                ; keep the cursor inside the visible part
        cmp escr
        bcs e1
        sta escr
e1      lda escr
        clc
        adc #EDIT_W-1
        cmp epos
        bcs e2
        lda epos
        sec
        sbc #EDIT_W-1
        sta escr
e2      lda #EDIT_X
        sta CUR_COL
        ldx escr
lp      stx t
        cpx elen
        bcs end
        lda ebuf,x
        jsr ascii_int
        cpx epos
        bne pc
        eor #$80                ; inverse: the edit cursor
pc      jsr scr_char
        ldx t
        inx
        lda CUR_COL
        cmp #EDIT_X+EDIT_W
        bcc lp
        rts
end     cpx epos                ; cursor after the last character
        bne done
        lda #$80                ; inverse space
        jsr scr_char
done    rts
t       dta 0
.endp

; entry_addr: blank entry line with "A1:" at the left
.proc entry_addr
        lda #SCR_BANK
        jsr vbxe_bank
        lda #ATTR_ENTRY         ; (light blue / green while typing a label / value)
        ldx editing
        beq a
        lda #ATTR_ENTRYL
        ldx emode
        dex
        bne a
        lda #ATTR_ENTRYV        ; (green: point mode, teal: edit mode)
        ldx pmode
        bne a
        lda #ATTR_ENTRYE
a       sta CUR_ATTR
        ldx #ROW_ENTRY
        lda #0
        jsr scr_fill_row
        lda #1
        sta CUR_COL
        lda cur_c               ; (while typing: the cell being entered)
        ldx cur_r
        ldy editing
        beq ad
        lda ent_c
        ldx ent_r
ad      stx ar
        jsr colname
        lda cn_buf
        jsr scr_char
        lda cn_len
        cmp #2
        bne r
        lda cn_buf+1
        jsr scr_char
r       lda ar
        clc
        adc #1
        sta NUM
        lda #0
        sta NUM+1
        tax
        jsr scr_numw
        lda #$1A                ; internal ':'
        jmp scr_char
ar      dta 0
.endp

; ent_set: the cell being entered is the cursor's
.proc ent_set
        lda cur_c
        sta ent_c
        lda cur_r
        sta ent_r
        lda #0
        sta pref_on
        rts
.endp

; pt_end: end a pointed reference: the cursor back on the entry cell
.proc pt_end
        lda #0
        sta pref_on
        lda ent_c
        sta pc_c
        cmp cur_c
        bne m
        lda ent_r
        cmp cur_r
        beq x
m       lda ent_r
        sta pc_r
        jmp set_cur
x       rts
.endp
ent_c   dta 0
ent_r   dta 0
pmode   dta 0                   ; numbers and formulas: 1 point mode, 0 edit mode
pref_on dta 0                   ; ebuf[pref_s..+pref_n) is the cell pointed at
pref_s  dta 0
pref_n  dta 0

; draw_entry: entry line when not editing: address, contents, column width
.proc draw_entry
        lda editing             ; (a redraw while pointing: the entry)
        jne draw_edit
        jsr entry_addr
        lda cur_c
        sta st_c
        lda cur_r
        sta st_r
        jsr cell_get
        bcs wid
        jsr cell_text
        lda #EDIT_X
        sta CUR_COL
        ldx #0
lp      cpx elen
        beq wid
        stx t
        lda ebuf,x
        jsr ascii_int
        jsr scr_char
        ldx t
        inx
        cpx #68-EDIT_X
        bne lp
wid     lda #70
        sta CUR_COL
        ldx #<s_width
        lda #>s_width
        jsr scr_print
        ldx cur_c
        lda colw,x
        sta NUM
        lda #0
        sta NUM+1
        tax
        jmp scr_numw
t       dta 0
.endp

; mode_word: Ready / Label / Value at the left of the status line
.proc mode_word
        lda #SCR_BANK
        jsr vbxe_bank
        lda #ATTR_STATUS
        sta CUR_ATTR
        lda #ROW_STATUS
        sta CUR_ROW
        lda #1
        sta CUR_COL
        ldx #<s_ready
        lda #>s_ready
        ldy editing
        beq p
        ldx #<s_label
        lda #>s_label
        ldy emode
        beq p
        ldx #<s_value
        lda #>s_value
        ldy pmode
        beq p
        ldx #<s_point
        lda #>s_point
p       jmp scr_print
.endp

; status_msg: show message (X lo, A hi) in white on red on the status line,
; with a beep, until the next key
.proc status_msg
        stx SRC
        sta SRC+1
        jsr beep
        lda #SCR_BANK
        jsr vbxe_bank
        lda #ATTR_ERROR
        sta CUR_ATTR
        lda #ROW_STATUS
        sta CUR_ROW
        lda #1
        sta CUR_COL
        ldx #42                 ; clear the message area
c       stx t
        lda #0
        jsr scr_char
        ldx t
        dex
        bne c
        lda #1
        sta CUR_COL
        ldx SRC
        lda SRC+1
        jsr scr_print
        lda #1
        sta msg_on
        rts
t       dta 0
.endp

; erase_cell: Shift+Delete on the sheet
.proc erase_cell
        lda sel_on
        bne range
        lda cur_c
        sta st_c
        lda cur_r
        sta st_r
        jsr erase1
        jmp done
range   jsr sel_bounds          ; erase every cell in the selection
        lda r1
        sta st_r
rl      lda c1
        sta st_c
cl      jsr erase1
        lda st_c
        cmp c2
        beq rn
        inc st_c
        bne cl
rn      lda st_r
        cmp r2
        beq rd
        inc st_r
        bne rl
rd      lda #0
        sta sel_on
done    jsr recalc_auto
        jsr view_draw
        jmp draw_status
.endp

editing dta 0
emode   dta 0                   ; 0 label, 1 value
elen    dta 0
epos    dta 0
escr    dta 0
msg_on  dta 0
gfmt    dta $08, $00, $00, $00  ; global format: precision 2, fixed, right (+ header byte $97)

s_ready   dta d'Ready',$FF
s_label   dta d'Label',$FF
s_value   dta d'Value',$FF
s_point   dta d'Point',$FF
s_syntax  dta d'Syntax error',$FF
s_full    dta d'Out of memory',$FF

ebuf    .ds 130

        icl 'keytab.asm'

; recalc_auto: recalculate unless recalc is manual
.proc recalc_auto
        lda auto_on
        beq x
        jmp recalc
x       rts
.endp
