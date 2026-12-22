; ---------------------------------------------------------------------------
; lbl.asm - overlay OV_LBL (milestone 10): Command > Use labels (/U cell)
;
; SynCalc's manual (p. 90, 123): "declares the row and column that intersect
; at cell as label row and column. Once declared, you may reference cells
; using the labels in the designated row and column separated by an
; underline". JAN_SALES is the cell in the column whose label (in the label
; row) is JAN and the row whose label (in the label column) is SALES. The
; labels are only for typing: the entry is stored, and shown again, with
; cell addresses. Not saved in the file (SynCalc doesn't either).
;
; x_lsub runs on a value entry before it is tokenized, when labels are on:
; each word with an underline in it (letters, digits, _) becomes the cell's
; address, so the formula code never sees the labels.
; ---------------------------------------------------------------------------

; x_ulab: Command > Use labels. Offers the label cell (or the cursor's);
; an empty answer turns labels off.
.proc x_ulab
        lda #0
        sta ilen
        lda lbl_on
        beq c
        lda lbl_c
        ldx lbl_r
        jmp p
c       lda cur_c
        ldx cur_r
p       jsr cell_put4
        lda #<s_ulab
        sta ask_p
        lda #>s_ulab
        sta ask_p+1
        jsr ask
        jcs x
        lda ilen
        beq off
        jsr parse_cell
        bcs bad
        lda rd_col
        sta lbl_c
        lda rd_row
        sta lbl_r
        lda #1
        sta lbl_on
        ldx #0
m1      lda s_lon,x
        cmp #$FF
        beq m2
        sta lb_mbuf,x
        inx
        bne m1
m2      stx lb_mi
        lda lbl_c               ; "Labels: Column A, Row 1"
        jsr colname
        ldy #0
m3      lda cn_buf,y
        jsr lb_mput
        iny
        cpy cn_len
        bne m3
        ldy #0
m4      lda s_lcol,y
        cmp #$FF
        beq m5
        jsr lb_mput
        iny
        bne m4
m5      lda lbl_r
        clc
        adc #1
        sta NUM
        lda #0
        adc #0
        sta NUM+1
        jsr num_dec
        ldy #0
m6      lda dbuf,y
        jsr lb_mput
        iny
        cpy dlen
        bne m6
        lda #$FF
        jsr lb_mput
        ldx #<lb_mbuf
        lda #>lb_mbuf
        jmp status_msg
off     lda #0
        sta lbl_on
        ldx #<s_loff
        lda #>s_loff
        jmp status_msg
bad     ldx #<s_badcell
        lda #>s_badcell
        jmp status_msg
x       rts
.endp

.proc lb_mput                      ; A -> lb_mbuf (keeps Y)
        ldx lb_mi
        sta lb_mbuf,x
        inc lb_mi
        rts
.endp
lb_mi      dta 0
lb_mbuf    .ds 40

s_ulab  dta d'Use the labels in the Column and Row of cell:',$FF
s_lon   dta d'Labels: Column ',$FF
s_lcol  dta d', Row ',$FF
s_loff  dta d'Labels off',$FF

; ===========================================================================
; x_lsub: ebuf/elen with labels replaced by cell addresses. C clear = done
; (ebuf rewritten, $9B after it); C set = a label was not found or the entry
; got too long (message shown, ebuf as it was).
.proc x_lsub
        lda #0
        sta lb_si
        sta lb_di
lp      ldx lb_si
        cpx elen
        bcs done
        lda ebuf,x
        jsr lb_is_w
        bcs cpy1                ; not a word character: copy it
        stx lb_ws                  ; a word: its end, and an underline in it?
        lda #$FF
        sta lb_us
w1      inx
        cpx elen
        bcs w2
        lda ebuf,x
        jsr lb_is_w
        bcs w2
        cmp #'_'
        bne w1
        lda lb_us
        bpl w1
        stx lb_us
        jmp w1
w2      stx lb_we
        lda lb_us
        bmi plain
        jsr lb_lookup              ; JAN_SALES -> rd_col, rd_row
        bcs nf
        jsr lb_addr                ; -> lb_obuf
        bcs long
        lda lb_we
        sta lb_si
        jmp lp
plain   ldx lb_ws                  ; copy the word as it is
pl      cpx lb_we
        beq pe
        lda ebuf,x
        jsr lb_out
        bcs long
        inx
        bne pl
pe      stx lb_si
        jmp lp
cpy1    jsr lb_out
        bcs long
        inc lb_si
        jmp lp

done    ldx lb_di                  ; lb_obuf -> ebuf
        stx elen
        lda #$9B
        sta ebuf,x
c       dex
        bmi ok
        lda lb_obuf,x
        sta ebuf,x
        jmp c
ok      clc
        rts
nf      ldx #<s_nolab
        lda #>s_nolab
        bne msg
long    ldx #<s_llong
        lda #>s_llong
msg     jsr status_msg
        sec
        rts
.endp
lb_si      dta 0
lb_di      dta 0
lb_ws      dta 0
lb_we      dta 0
lb_us      dta 0
lb_obuf    .ds MAX_VALUE+1

s_nolab dta d'Label not found',$FF
s_llong dta d'Entry too long',$FF

; lb_is_w: C clear if A is a letter, a digit or _
.proc lb_is_w
        cmp #'_'
        beq y
        cmp #'0'
        bcc n
        cmp #'9'+1
        bcc y
        cmp #'A'
        bcc n
        cmp #'Z'+1
        bcc y
        cmp #'a'
        bcc n
        cmp #'z'+1
        bcc y
n       sec
        rts
y       clc
        rts
.endp

; lb_out: A -> lb_obuf[lb_di++] (keeps X). C set = too long
.proc lb_out
        ldy lb_di
        cpy #MAX_VALUE
        bcs x
        sta lb_obuf,y
        inc lb_di
        clc
x       rts
.endp

; lb_addr: rd_col, rd_row as A1 text -> lb_obuf. C set = too long
.proc lb_addr
        lda rd_col
        jsr colname
        ldy #0
c       sty t
        lda cn_buf,y
        clc
        adc #$20
        jsr lb_out
        bcs x
        ldy t
        iny
        cpy cn_len
        bne c
        lda rd_row
        clc
        adc #1
        sta NUM
        lda #0
        adc #0
        sta NUM+1
        jsr num_dec
        ldy #0
d       sty t
        lda dbuf,y
        clc
        adc #$20
        jsr lb_out
        bcs x
        ldy t
        iny
        cpy dlen
        bne d
        clc
x       rts
t       dta 0
.endp

; lb_lookup: the word ebuf[lb_ws..us) is a column label (in row lbl_r), the word
; ebuf[lb_us+1..we) a row label (in column lbl_c) -> rd_col, rd_row.
; C set = either is not there
.proc lb_lookup
        lda lb_ws                  ; the column label
        sta lb_ka
        lda lb_us
        sta lb_kb
        lda #0
        sta k
cl      lda k
        sta st_c
        lda lbl_r
        sta st_r
        jsr lb_match
        bcc cf
        inc k
        lda k
        cmp #SHEET_COLS
        bne cl
        sec
        rts
cf      lda k
        sta rd_col
        ldx lb_us                  ; the row label
        inx
        stx lb_ka
        lda lb_we
        sta lb_kb
        lda #0
        sta k
rl      lda lbl_c
        sta st_c
        lda k
        sta st_r
        jsr lb_match
        bcc rf
        inc k
        lda k
        cmp #255
        bne rl
        sec
        rts
rf      lda k
        sta rd_row
        clc
        rts
k       dta 0
.endp

; lb_match: C clear if cell (st_c, st_r) is a label that reads ebuf[lb_ka..kb)
; (capitals and small letters alike, spaces around the label ignored)
.proc lb_match
        lda lb_kb                  ; an empty half never matches
        cmp lb_ka
        beq no
        jsr cell_get
        bcs no
        lda cellbuf
        and #$C0
        cmp #$40
        bne no
        lda cellbuf+3
        and #$7F
        tax
        beq no
t       dex                     ; trailing spaces off
        bmi no
        lda cellbuf+REC_HDR,x
        cmp #' '
        beq t
        inx
        stx le
        ldy #0                  ; leading spaces off
l       lda cellbuf+REC_HDR,y
        cmp #' '
        bne g
        iny
        bne l
g       ldx lb_ka
c       cpx lb_kb
        beq e
        cpy le
        beq no
        lda cellbuf+REC_HDR,y
        jsr upper
        sta ch
        lda ebuf,x
        jsr upper
        cmp ch
        bne no
        inx
        iny
        bne c
e       cpy le                  ; both at their ends
        bne no
        clc
        rts
no      sec
        rts
le      dta 0
ch      dta 0
.endp
lb_ka      dta 0
lb_kb      dta 0

; ===========================================================================
; x_ptkey: cell point mode (milestone 10 step 4), as SynCalc's green entry
; window: while typing a number or formula, Ctrl+arrows move the sheet
; cursor and the cell it is on appears in the entry at the edit cursor; each
; further move replaces that address. Typing anything else ends it (the
; cursor goes back to the entry cell). A = 0 up, 1 down, 2 left, 3 right,
; or $FF: the cell in pc_c, pc_r (a mouse click).
.proc x_ptkey
        sta pd
        lda pref_on
        bne h
        lda epos                ; a new reference at the edit cursor
        sta pref_s
        lda #0
        sta pref_n
h       lda pd
        bmi at
        lda cur_c
        sta pc_c
        lda cur_r
        sta pc_r
        lda pd
        bne d1
        lda pc_r                ; up
        beq at
        dec pc_r
        jmp at
d1      cmp #1
        bne d2
        lda pc_r                ; down
        cmp #SHEET_ROWN-1
        bcs at
        inc pc_r
        jmp at
d2      cmp #2
        bne d3
        lda pc_c                ; left
        beq at
        dec pc_c
        jmp at
d3      lda pc_c                ; right
        cmp #SHEET_COLS-1
        bcs at
        inc pc_c
at      lda pc_c                ; its address
        sta rd_col
        lda pc_r
        sta rd_row
        lda #0
        sta lb_di
        jsr lb_addr
        lda elen                ; room for it in place of the old one?
        sec
        sbc pref_n
        clc
        adc lb_di
        cmp #MAX_VALUE+1
        jcs x
        lda pref_n              ; the old address out
        beq ins
        ldx pref_s
dl      txa
        clc
        adc pref_n
        tay
        cpy elen
        bcs dd
        lda ebuf,y
        sta ebuf,x
        inx
        bne dl
dd      lda elen
        sec
        sbc pref_n
        sta elen
ins     ldx elen                ; the new one in: make room
        dex
mr      cpx pref_s
        bmi mi
        bcc mi
        txa
        clc
        adc lb_di
        tay
        lda ebuf,x
        sta ebuf,y
        dex
        cpx #$FF
        bne mr
mi      ldx pref_s
        ldy #0
mc      lda lb_obuf,y
        sta ebuf,x
        inx
        iny
        cpy lb_di
        bne mc
        lda elen
        clc
        adc lb_di
        sta elen
        stx epos
        lda lb_di
        sta pref_n
        lda #1
        sta pref_on
        lda pmode               ; (a click switches to point mode)
        bne s
        lda #1
        sta pmode
        jsr mode_word
s       lda sel_on              ; no selection while pointing
        beq c
        lda #0
        sta sel_on
        lda #1
        sta wipe
c       jmp set_cur             ; (the entry is drawn with the cursor)
x       rts
pd      dta 0
.endp
