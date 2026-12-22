; ---------------------------------------------------------------------------
; expert.asm - overlay OV_EXP (milestone 7 step 3): SynCalc's expert user
; commands, typed after / on the sheet, e.g. /FP3 A1:D10 or /LLW A1 D1:TAX.
;
; Each command in ctab runs the same menu command the menus do. Its
; parameters become the answers to that command's questions, queued as key
; presses for getkey (a cell range becomes the selection instead, and the
; cursor goes back afterwards). A command that runs out of answers is
; cancelled, as Esc would.
;
; ctab entry: the command's letters, 0, a script, 0, the action address.
; Script operations:
;   K c   answer with the key c          N     a number from the line
;   T     a letter from the line         F     a word from the line (a cell,
;   D c   a letter, or c if none                range or file name)
;   O     a letter if there is one       G     a range: the selection
;   S     keep a word for later          P     answer with the word kept
;   A     ignore the rest of the line
; ---------------------------------------------------------------------------

OP_K = 1
OP_T = 2
OP_D = 3
OP_O = 4
OP_N = 5
OP_F = 6
OP_G = 7
OP_S = 8
OP_P = 9
OP_A = 10

.proc x_expert
        lda #<s_cmd
        sta ask_p
        lda #>s_cmd
        sta ask_p+1
        lda #0
        sta ilen
        sta kq_n
        sta kq_i
        sta xsel
        sta stn
        jsr ask
        bcc go
        rts
go      ldx ilen                ; the line, to ebuf for the cell readers
        stx elen
        lda #$9B
        sta ebuf,x
c       dex
        bmi cpd
        lda ibuf,x
        sta ebuf,x
        jmp c
cpd     lda #0
        sta ti
        jsr skipsp
        ldx ti                  ; (a / typed again is fine)
        lda ebuf,x
        cmp #'/'
        bne s0
        inc ti
        jsr skipsp
s0      lda #<ctab
        sta ep
        lda #>ctab
        sta ep+1
ent     lda ti                  ; does this entry's name start the line?
        sta tp
        jsr nextb
        jeq bad                 ; end of the table
cl      ldx tp
        cmp ebuf,x
        bne mism
        inc tp
        jsr nextb
        bne cl
        lda tp
        sta ti
        jsr expand              ; # ! ; in the parameters
        jmp script
mism    jsr nextb               ; no: past its name, script and action
        bne mism
sk      jsr nextb
        beq sk2
        cmp #OP_K               ; (K and D carry a character)
        beq sk1
        cmp #OP_D
        bne sk
sk1     jsr nextb
        jmp sk
sk2     jsr nextb
        jsr nextb
        jmp ent

script  jsr nextb
        jeq fin
        cmp #OP_K
        bne o2
        jsr nextb
        jsr feed
        jmp script
o2      cmp #OP_T
        bne o3
        jsr skipsp
        jsr letter
        jcs bad
        jsr feed
        jmp script
o3      cmp #OP_D
        bne o4
        jsr nextb
        sta t
        jsr skipsp
        jsr letter
        bcc o3f
        lda t
o3f     jsr feed
        jmp script
o4      cmp #OP_O
        bne o5
        jsr skipsp
        jsr letter
        bcs script
        jsr feed
        jmp script
o5      cmp #OP_N
        bne o6
        jsr number
        bcs bad
        jmp script
o6      cmp #OP_F
        bne o7
        jsr word
        bcs bad
        jsr feed_w
        jmp script
o7      cmp #OP_G
        bne o8
        jsr range
        bcs bad
        jmp script
o8      cmp #OP_S
        bne o9
        jsr word
        bcs bad
        ldx #0
o8c     lda wtxt,x
        sta stx_,x
        inx
        cpx wn
        bne o8c
        stx stn
        jmp script
o9      cmp #OP_P
        bne o10
        ldx #0
o9c     lda stx_,x
        sta wtxt,x
        inx
        cpx stn
        bne o9c
        stx wn
        jsr feed_w
        jmp script
o10     lda elen                ; A: the rest does not matter
        sta ti
        jmp script

fin     jsr nextb               ; the action, and nothing left over
        sta xv
        jsr nextb
        sta xv+1
        jsr skipsp
        lda ti
        cmp elen
        bne bad
        clc
        rts
bad     jsr x_after
        ldx #<s_illegal
        lda #>s_illegal
        jsr status_msg
        sec
        rts
t       dta 0
tp      dta 0
.endp

;expand: the parameters after the command name, with SynCalc's special
; characters written out: ; the cursor's cell, ! the lower-right cell of
; the sheet, # the whole sheet (A1 to the lower-right cell)
.proc expand
        lda ep                  ; (num_dec uses TMP, which holds ep)
        sta sv
        lda ep+1
        sta sv+1
        lda #0
        sta yo
        ldx ti
l       cpx elen
        bcs done
        lda ebuf,x
        inx
        stx xi
        cmp #';'
        beq cur
        cmp #'!'
        beq lr
        cmp #'#'
        beq all
        jsr out
        jmp nx
cur     lda cur_c
        ldx cur_r
        jsr cellt
        jmp nx
all     lda #'A'
        jsr out
        lda #'1'
        jsr out
        lda #':'
        jsr out
lr      ldx used_c              ; (the used area; A1 on an empty sheet)
        beq l0
        dex
l0      txa
        ldx used_r
        beq l1
        dex
l1      jsr cellt
nx      ldx xi
        jmp l
done    ldx ti                  ; back into the line
        ldy #0
c       cpy yo
        beq e
        lda xbuf,y
        sta ebuf,x
        inx
        iny
        bne c
e       stx elen
        lda #$9B
        sta ebuf,x
        lda sv
        sta ep
        lda sv+1
        sta ep+1
        rts
; cellt: column A, row X as text (D20)
cellt   stx r
        jsr colname
        ldx #0
ct      stx i
        lda cn_buf,x
        clc
        adc #$20
        jsr out
        ldx i
        inx
        cpx cn_len
        bne ct
        ldx r
        inx
        stx NUM
        lda #0
        sta NUM+1
        jsr num_dec
        ldx #0
dt      stx i
        lda dbuf,x
        clc
        adc #$20
        jsr out
        ldx i
        inx
        cpx dlen
        bne dt
        rts
out     ldy yo
        cpy #80
        bcs o1
        sta xbuf,y
        inc yo
o1      rts
xi      dta 0
yo      dta 0
sv      dta a(0)
r       dta 0
i       dta 0
.endp
xbuf    .ds 80

; nextb: the next byte of the table (Z set if 0)
.proc nextb
        ldy #0
        lda (ep),y
        inc ep
        bne x
        inc ep+1
x       tax
        rts
.endp
ep      = TMP                   ; (zero page)

; skipsp: past spaces in the line
.proc skipsp
        ldx ti
l       lda ebuf,x
        cpx elen
        bcs x
        cmp #' '
        bne x
        inx
        bne l
x       stx ti
        rts
.endp

; letter: the character at ti, taken (C set: none)
.proc letter
        ldx ti
        cpx elen
        bcs x
        lda ebuf,x
        cmp #' '
        beq no
        inc ti
        clc
        rts
no      sec
x       rts
.endp

; word: the characters up to a space -> wtxt, wn (C set: none)
.proc word
        jsr skipsp
        ldy #0
l       ldx ti
        cpx elen
        bcs e
        lda ebuf,x
        cmp #' '
        beq e
        sta wtxt,y
        iny
        inc ti
        bne l
e       sty wn
        tya
        beq no
        clc
        rts
no      sec
        rts
.endp

; number: digits -> answered (Shift+Clear, the digits, Return). C set: none
.proc number
        jsr skipsp
        ldy #0
l       ldx ti
        cpx elen
        bcs e
        lda ebuf,x
        cmp #'0'
        bcc e
        cmp #'9'+1
        bcs e
        sta wtxt,y
        iny
        inc ti
        bne l
e       sty wn
        tya
        bne feed_w
        sec
        rts
.endp

; feed_w: answer with wtxt (Shift+Clear first, Return after)
.proc feed_w
        lda #$76
        jsr fcode
        ldx #0
l       cpx wn
        beq r
        stx i
        lda wtxt,x
        jsr feed
        ldx i
        inx
        bne l
r       lda #$0C
        jsr fcode
        clc
        rts
i       dta 0
.endp

; feed: queue the key that types character A (letters as small letters:
; the dialogs take either)
.proc feed
        cmp #'A'
        bcc f0
        cmp #'Z'+1
        bcs f0
        ora #$20
f0      sta fc
        ldx #63
f1      lda kt_lo,x
        cmp fc
        beq got
        dex
        bpl f1
        ldx #63
f2      lda kt_sh,x
        cmp fc
        beq sh
        dex
        bpl f2
        rts
sh      txa
        ora #$40
        bne fcode
got     txa
.endp
; fcode: queue key code A
.proc fcode
        ldx kq_n
        cpx #48
        bcs x
        sta kq,x
        inc kq_n
x       rts
.endp
fc      dta 0

; range: a cell (A1), a block (A1:D10) or columns (B, B:D) at ti -> the
; selection. C set: not one
.proc range
        jsr skipsp
        jsr pcell
        jcs x
        lda pc
        sta a_c
        sta b_c
        lda pr
        sta a_r
        sta b_r
        ldx ti
        lda ebuf,x
        cmp #':'
        bne one
        inc ti
        jsr pcell
        bcs x
        lda pc
        sta b_c
        lda pr
        sta b_r
one     ldx ti                  ; the word ends here
        cpx elen
        beq e
        lda ebuf,x
        cmp #' '
        bne no
e       lda a_r                 ; both with rows, or neither (columns)
        cmp #$FF
        bne rows
        lda b_r
        cmp #$FF
        bne no
        lda cur_r
        sta a_r
        sta b_r
        jmp set
rows    lda b_r
        cmp #$FF
        beq no
set     lda xsel                ; keep the cursor and window to put back
        bne s1
        ldx #3
k       lda pane,x
        sta xcur,x
        dex
        bpl k
        inc xsel
s1      lda #1
        sta sel_on
        lda a_c
        sta sel_c
        lda a_r
        sta sel_r
        lda b_c
        sta cur_c
        lda b_r
        sta cur_r
        clc
        rts
no      sec
x       rts
a_c     dta 0
a_r     dta 0
b_c     dta 0
b_r     dta 0
.endp

; pcell: column letters and an optional row at ti -> pc, pr ($FF: no row)
.proc pcell
        jsr read_word
        jsr word_col
        bcs x
        lda rd_col
        sta pc
        lda #$FF
        sta pr
        ldx ti
        lda ebuf,x
        cmp #'0'
        bcc ok
        cmp #'9'+1
        bcs ok
        jsr read_row
        bcs x
        lda rd_row
        sta pr
ok      clc
x       rts
.endp
pc      dta 0
pr      dta 0

; x_after: after the command, the cursor back where it was (if a range was
; given)
.proc x_after
        lda xsel
        beq x
        ldx #3
r       lda xcur,x
        sta pane,x
        dex
        bpl r
        lda #0
        sta xsel
        sta sel_on
        inc wchg
        jmp view_draw
x       rts
.endp

; commands with no dialog of their own
x_rauto lda #1
        sta auto_on
        jmp act_recalc
x_rman  lda #0
        sta auto_on
        jmp draw_status
x_rcols lda #0
        beq rr
x_rrows lda #1
rr      sta by_rows
        lda auto_on
        beq rd
        jmp act_recalc
rd      jmp draw_status
x_tovf  lda #1
        sta text_ovf
        rts
x_tbnd  lda #0
        sta text_ovf
        rts

; ---------------------------------------------------------------------------
; the commands (longer names before shorter ones they start with)
ctab
        dta c'LLW',0, OP_S, OP_F, OP_P, 0, a(act_load)
        dta c'LSW',0, OP_F, 0, a(act_save)
        dta c'LDW',0, OP_F, OP_K, c'Y', 0, a(act_fdel)
        dta c'LDD',0, OP_F, OP_K, c'Y', 0, a(act_fdeld)
        dta c'LDT',0, OP_F, OP_K, c'Y', 0, a(act_fdelt)
        dta c'LRW',0, OP_F, OP_F, 0, a(act_fren)
        dta c'LRD',0, OP_F, OP_F, 0, a(act_frend)
        dta c'LRT',0, OP_F, OP_F, 0, a(act_frent)
        dta c'LLD',0, OP_T, OP_T, OP_F, OP_F, 0, a(act_lddif)
        dta c'LSD',0, OP_T, OP_F, OP_F, 0, a(act_svdif)
        dta c'LST',0, OP_F, OP_F, 0, a(act_svtxt)
        dta c'L',0, OP_A, 0, a(act_none)           ; DIF, text, format, delete, rename
        dta c'FUG',0, OP_T, 0, a(act_gunf)
        dta c'FU',0, OP_T, OP_G, 0, a(act_f9)
        dta c'FGW',0, OP_N, 0, a(act_gwid)
        dta c'FGL',0, OP_K, c'J', OP_K, c'L', 0, a(act_gfmt)
        dta c'FGC',0, OP_K, c'J', OP_K, c'C', 0, a(act_gfmt)
        dta c'FGR',0, OP_K, c'J', OP_K, c'R', 0, a(act_gfmt)
        dta c'FGM',0, OP_K, c'M', OP_N, 0, a(act_gfmt)
        dta c'FGP',0, OP_K, c'P', OP_N, 0, a(act_gfmt)
        dta c'FG.',0, OP_K, c'N', OP_K, c'.', 0, a(act_gfmt)
        dta c'FGF',0, OP_K, c'N', OP_K, c'F', 0, a(act_gfmt)
        dta c'FGS',0, OP_K, c'N', OP_K, c'S', 0, a(act_gfmt)
        dta c'FGE',0, OP_K, c'N', OP_K, c'E', 0, a(act_gfmt)
        dta c'FG-',0, OP_K, c'S', OP_K, c'-', 0, a(act_gfmt)
        dta c'FG(',0, OP_K, c'S', OP_K, c'(', 0, a(act_gfmt)
        dta c'FGD',0, OP_K, c'S', OP_K, c'D', 0, a(act_gfmt)
        dta c'FG',0, OP_T, 0, a(act_gfmt)          ; $ , % V O
        dta c'FL',0, OP_K, c'L', OP_G, 0, a(act_f0)
        dta c'FC',0, OP_K, c'C', OP_G, 0, a(act_f0)
        dta c'FR',0, OP_K, c'R', OP_G, 0, a(act_f0)
        dta c'FM',0, OP_N, OP_G, 0, a(act_f1)
        dta c'FP',0, OP_N, OP_G, 0, a(act_f2)
        dta c'F$',0, OP_G, 0, a(act_f3)
        dta c'F,',0, OP_G, 0, a(act_f4)
        dta c'F%',0, OP_G, 0, a(act_f5)
        dta c'F.',0, OP_K, c'.', OP_G, 0, a(act_f6)
        dta c'FF',0, OP_K, c'F', OP_G, 0, a(act_f6)
        dta c'FS',0, OP_K, c'S', OP_G, 0, a(act_f6)
        dta c'FE',0, OP_K, c'E', OP_G, 0, a(act_f6)
        dta c'F-',0, OP_K, c'-', OP_G, 0, a(act_f7)
        dta c'F(',0, OP_K, c'(', OP_G, 0, a(act_f7)
        dta c'FD',0, OP_K, c'D', OP_G, 0, a(act_f7)
        dta c'FV',0, OP_K, c'V', OP_G, 0, a(act_f8)
        dta c'FO',0, OP_K, c'O', OP_G, 0, a(act_f8)
        dta c'FW',0, OP_N, OP_G, 0, a(act_width)
        dta c'E#',0, OP_K, c'Y', 0, a(act_wipe)
        dta c'E',0, OP_G, 0, a(act_erase)
        dta c'RF',0, 0, a(act_force)
        dta c'RA',0, 0, a(x_rauto)
        dta c'RM',0, 0, a(x_rman)
        dta c'RC',0, 0, a(x_rcols)
        dta c'RR',0, 0, a(x_rrows)
        dta c'R',0, 0, a(act_recalc)
        dta c'O',0, 0, a(x_tovf)
        dta c'B',0, 0, a(x_tbnd)
        dta c'C',0, OP_F, OP_F, 0, a(act_copy)
        dta c'M',0, OP_F, OP_F, 0, a(act_move)
        dta c'IR',0, OP_K, c'R', OP_F, 0, a(act_ins)
        dta c'IC',0, OP_K, c'C', OP_F, 0, a(act_ins)
        dta c'DR',0, OP_K, c'R', OP_F, 0, a(act_del)
        dta c'DC',0, OP_K, c'C', OP_F, 0, a(act_del)
        dta c'G',0, OP_F, 0, a(act_goto)
        dta c'S',0, OP_T, OP_F, OP_F, OP_F, 0, a(act_sort)
        dta c'W',0, OP_D, c'S', OP_O, 0, a(act_win)
        dta c'T',0, OP_D, c'C', 0, a(act_titl)
        dta c'H',0, 0, a(act_head)
        dta c'P',0, OP_T, OP_F, OP_K, c'N', 0, a(act_print) ; /PW A1:D10, /PC (normal size)
        dta c'U',0, OP_F, 0, a(act_ulab)
        dta c'K',0, OP_A, 0, a(act_none)
        dta 0

s_cmd   dta d'Command (as in SynCalc):  /',$FF
s_illegal dta d'Illegal command',$FF

wtxt    .ds 40
wn      dta 0
stx_    .ds 40
stn     dta 0
