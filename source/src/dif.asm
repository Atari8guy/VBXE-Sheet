; ---------------------------------------------------------------------------
; dif.asm - overlay OV_DATA (milestone 8 step 2): Data > Load DIF, Save DIF
; and Save text, as SynCalc writes and reads them (checked in SynCalc 1985):
;
; DIF: TABLE 0,1 "" / VECTORS 0,items / TUPLES 0,groups / DATA 0,0 "", then
; for each group -1,0 BOT and its items, then -1,0 EOD. Order R: a group is a
; column of the range (items down it); order C: a group is a row. Loading
; uses the same meaning, so a file comes back as it was saved with the same
; letter. Numbers are 0,value V (the OS's own number text: 12.5, 1E+10,
; 1.0E-03; an error cell is 0,0); labels and blanks are 1,0 "text" / "".
; Loading: Overlay puts the incoming numbers and labels in; Add, Subtract,
; Multiply and Divide combine an incoming number with the cell's value (a
; label or blank counts 0; dividing by 0 gives E) and leave a constant. An
; incoming label replaces the cell whatever the operation; an incoming ""
; leaves the cell as it is.
; Text: each row of the range as the screen shows it (formats, widths,
; margins), with the column letters and row numbers when headings are on,
; each line ending with Return. Cells are drawn by the screen code on the
; unseen row 24 and read back.
; ---------------------------------------------------------------------------

DROW    = 24                    ; screen row used for Save text (off screen)
IOB     = savebuf               ; 256-byte file buffer
LBUF    = savebuf+256           ; one DIF line

; ===========================================================================
; x_dask: the questions, before the file. C set = cancelled
.proc x_dask
        lda dsub
        beq ld
        cmp #1
        beq sd
        cmp #3
        bne st
        lda #<s_ptype           ; Print: W worksheet or C contents, the range
        ldx #>s_ptype
        ldy #k_pt-k_tab4
        jsr pick4
        bcs x
        cmp #'W'
        beq pw
        inc dsub                ; 4: contents
pw      ldx #2                  ; to P:
pn      lda s_pdev,x
        sta fname,x
        dex
        bpl pn
        jsr sel_txt4
        lda #<s_prng
        ldx #>s_prng
        jsr rng
        bcs x
        lda #<s_psize           ; normal or small (condensed) print
        ldx #>s_psize
        ldy #k_ps-k_tab4
        jsr pick4
        bcs x
        sta dop
        clc
        rts
st      jsr sel_txt4            ; Save text: the range
        lda #<s_trng
        ldx #>s_trng
        jmp rng
sd      jsr order               ; Save DIF: order, range
        bcs x
        jsr sel_txt4
        lda #<s_drng
        ldx #>s_drng
rng     jsr ask_rng4
        bcs x
        lda yc1                 ; (dc1 dr1 dc2 dr2 / yc1 yc2 yr1 yr2)
        sta dc1
        lda yc2
        sta dc2
        lda yr1
        sta dr1
        lda yr2
        sta dr2
        clc
x       rts
ld      jsr order               ; Load DIF: order, operation, cell
        bcs x
        lda #<s_op
        ldx #>s_op
        ldy #k_op-k_tab4
        jsr pick4
        bcs x
        cmp #'0'                ; (SynCalc's /LLDR0: 0 for overlay)
        bne o1
        lda #'O'
o1      sta dop
        lda #0                  ; at the cursor
        sta ilen
        lda cur_c
        ldx cur_r
        jsr cell_put4
        lda #<s_dat
        ldx #>s_dat
        jsr ask_rng4
        bcs x
        lda yc1
        sta dc1
        lda yr1
        sta dr1
        clc
        rts
.endp

.proc order
        lda #<s_ord
        ldx #>s_ord
        ldy #k_ord-k_tab4
        jsr pick4
        bcs x
        sta dord
x       rts
.endp

; x_ddo: the work, once the file is chosen (fname)
.proc x_ddo
        lda dsub
        bne s
        jmp do_ld
s       cmp #1
        bne t
        jmp do_sd
t       cmp #4
        bne t2
        jmp do_pc
t2      jmp do_st               ; (2 save text, 3 print the worksheet)
.endp

; ===========================================================================
; Save DIF
.proc do_sd
        lda #8
        jsr dopen
        jmi err
        lda dc2                 ; columns and rows
        sec
        sbc dc1
        sta d_nc
        inc d_nc
        lda dr2
        sec
        sbc dr1
        sta d_nr
        inc d_nr
        ldx d_nr                  ; R: groups are columns, items rows
        ldy d_nc
        lda dord
        cmp #'R'
        beq r
        ldx d_nc
        ldy d_nr
r       stx ni
        sty ng
        ldx #<h1                ; TABLE 0,1 "" VECTORS 0,
        ldy #>h1
        jsr wstr
        lda ni
        jsr wnum
        ldx #<h2                ; "" TUPLES 0,
        ldy #>h2
        jsr wstr
        lda ng
        jsr wnum
        ldx #<h3                ; "" DATA 0,0 ""
        ldy #>h3
        jsr wstr
        lda #0
        sta g
gl      ldx #<s_bot
        ldy #>s_bot
        jsr wstr
        lda #0
        sta i
il      lda dord                ; the cell of group g, item i
        cmp #'R'
        bne c
        lda g
        ldx i
        jmp at
c       lda i
        ldx g
at      clc
        adc dc1
        sta st_c
        txa
        clc
        adc dr1
        sta st_r
        jsr witem
        inc i
        lda i
        cmp ni
        bne il
        inc g
        lda g
        cmp ng
        bne gl
        ldx #<s_eod
        ldy #>s_eod
        jsr wstr
        lda #$9B
        jsr wbyte
        jsr dclose
        jmi err
        ldx #<s_dsav
        lda #>s_dsav
        jmp with_name
err     jmp derr
.endp
d_nc      dta 0
d_nr      dta 0
ni      dta 0
ng      dta 0
g       dta 0
i       dta 0

; witem: the cell at (st_c, st_r) as a DIF item
.proc witem
        jsr cell_get
        bcs blank
        lda cellbuf
        and #$C0
        cmp #$40
        beq lab
        cmp #$80
        bne blank
        lda cellbuf+2           ; an error: 0
        and #$20
        bne zero
        ldx #<s_num             ; 0,
        ldy #>s_num
        jsr wstr
        ldx #5
v       lda cellbuf+4,x
        sta FR0,x
        dex
        bpl v
        jsr FASC
        ldy #0
f       lda (INBUFF),y
        pha
        and #$7F
        jsr wbyte
        pla
        bmi fe
        iny
        bne f
fe      lda #$9B
        jsr wbyte
        ldx #<s_vl
        ldy #>s_vl
        jmp wstr
zero    ldx #<s_zero            ; 0,0 V
        ldy #>s_zero
        jmp wstr
lab     ldx #<s_str             ; 1,0 "text"
        ldy #>s_str
        jsr wstr
        lda cellbuf+3
        and #$7F
        sta n
        ldx #0
l       cpx n
        beq le
        lda cellbuf+REC_HDR,x
        stx t
        jsr wbyte
        ldx t
        inx
        bne l
le      lda #'"'
        jsr wbyte
        lda #$9B
        jmp wbyte
blank   ldx #<s_dblank           ; 1,0 ""
        ldy #>s_dblank
        jmp wstr
n       dta 0
t       dta 0
.endp

; ===========================================================================
; Load DIF
.proc do_ld
        lda #4
        jsr dopen
        jmi err
        lda #0
        sta rp
        sta rn
        sta eof
h       jsr rline               ; past the header: up to DATA, and its 2 lines
        jcs done
        ldx #<s_data
        ldy #>s_data
        jsr is_line
        bne h
        jsr rline
        jsr rline
        lda #$FF                ; no group yet
        sta g
nx      jsr rline               ; type line, then value line
        jcs done
        lda LBUF
        sta ty
        ldx #0                  ; the number after the comma -> numtxt
c       lda LBUF,x
        inx
        cpx ll
        bcs d_nc
        cmp #','
        bne c
d_nc      ldy #0                  ; (kept: the next line goes in LBUF)
nt      cpx ll
        bcs ntd
        lda LBUF,x
        sta numtxt,y
        inx
        iny
        cpy #30
        bne nt
ntd     lda #$9B
        sta numtxt,y
        jsr rline
        lda ty
        cmp #'-'
        bne item
        ldx #<s_eodw            ; -1,0: BOT or EOD
        ldy #>s_eodw
        jsr is_line
        beq done
        inc g
        lda #0
        sta i
        jmp nx
item    lda g                   ; (before the first BOT: ignored)
        cmp #$FF
        beq nx
        lda dord                ; the cell: R: group = column, C: group = row
        cmp #'R'
        bne cc
        lda g
        ldx i
        jmp at
cc      lda i
        ldx g
at      clc
        adc dc1
        bcs skip
        cmp #SHEET_COLS
        bcs skip
        sta st_c
        txa
        clc
        adc dr1
        bcs skip
        cmp #SHEET_ROWN
        bcs skip
        sta st_r
        lda ty
        cmp #'1'
        beq str
        jsr put_num
        bcs full
        jmp skip
str     jsr put_lab
        bcs full
skip    inc i
        jmp nx
done    jsr dclose
        ldx #<s_dwork
        lda #>s_dwork
        jsr with_note
        jsr recalc_auto
        inc wchg
        jsr view_draw
        ldx #<s_dload
        lda #>s_dload
        jmp with_name
full    jsr dclose
        inc wchg
        jsr view_draw
        ldx #<s_full
        lda #>s_full
        jmp status_msg
err     jmp derr
.endp
ty      dta 0
numtxt  .ds 32

; is_line: is LBUF the string at X lo / Y hi (0 at its end)? Z set = yes
.proc is_line
        stx SRC
        sty SRC+1
        ldy #0
l       lda (SRC),y
        beq e
        cmp LBUF,y
        bne x
        iny
        bne l
e       cpy ll
x       rts
.endp

; old_fmt: (st_c, st_r) as it is: its format kept for the new entry (as an
; entry typed there would). C set = protected against entry
.proc old_fmt
        lda #0
        sta of_ok
        sta cur_ok
        jsr cell_get
        bcs x
        lda cellbuf+3
        bmi pr
        lda cellbuf+1
        and #$04
        sta of_ok
        ldx #2
o       lda cellbuf,x
        sta of0,x
        dex
        bpl o
        lda cellbuf             ; a value (not an error): its number
        and #$C0
        cmp #$80
        bne x
        lda cellbuf+2
        and #$20
        bne x
        inc cur_ok
        ldx #5
v       lda cellbuf+4,x
        sta curv,x
        dex
        bpl v
x       clc
        rts
pr      sec
        rts
.endp
cur_ok  dta 0
curv    .ds 6

; put_num: the number at LBUF+nofs (V, or an error) into the cell, by dop.
; C set = no room
.proc put_num
        jsr old_fmt
        jcs ok                  ; (protected: left alone)
        lda #<numtxt
        sta INBUFF
        lda #>numtxt
        sta INBUFF+1
        lda #0
        sta CIX
        jsr AFP                 ; the incoming number
        bcs bad
        ldx #<s_v               ; its second line must be V
        ldy #>s_v
        jsr is_line1
        bne bad
        lda dop
        cmp #'O'
        beq store
        jsr FMOVE               ; incoming -> FR1, the cell's value -> FR0
        ldx #5
        lda cur_ok
        bne cv
z       lda #0
        sta FR0,x
        dex
        bpl z
        bmi opr
cv      lda curv,x
        sta FR0,x
        dex
        bpl cv
opr     lda dop
        cmp #'+'
        bne o1
        jsr FADD
        jmp res
o1      cmp #'-'
        bne o2
        jsr FSUB
        jmp res
o2      cmp #'*'
        bne o3
        jsr FMUL
        jmp res
o3      lda FR1                 ; /: by zero is an error
        beq bad
        jsr FDIV
res     bcs bad
store   lda #$80                ; a constant: its value, TK_NUM value
        jsr new_fmt
        lda #7
        sta cellbuf+3
        lda #TK_NUM
        sta cellbuf+REC_HDR
        ldx #5
s       lda FR0,x
        sta cellbuf+4,x
        sta cellbuf+REC_HDR+1,x
        dex
        bpl s
        jmp cell_put
bad     lda #$80                ; an error: the formula 1/0, which stays E
        jsr new_fmt
        lda #15
        sta cellbuf+3
        lda cellbuf+2
        ora #$20
        sta cellbuf+2
        ldx #14
e       lda e_tok,x
        sta cellbuf+REC_HDR,x
        dex
        bpl e
        ldx #5
ez      lda #0
        sta cellbuf+4,x
        dex
        bpl ez
        jmp cell_put
ok      clc
        rts
.endp
e_tok   dta TK_NUM, $40, $01, 0, 0, 0, 0, TK_DIV, TK_NUM, 0, 0, 0, 0, 0, 0

; is_line1: (the value line is LBUF) - as is_line
is_line1 = is_line

; put_lab: the "text" in LBUF into the cell ("" leaves it). C set = no room
.proc put_lab
        lda ll                  ; between the quotes
        cmp #2
        bcc ok
        lda LBUF
        cmp #'"'
        bne ok
        ldx ll
        dex
        lda LBUF,x
        cmp #'"'
        bne q
        dex
q       stx n                   ; (the characters between the quotes)
        txa
        beq ok                  ; ""
        jsr old_fmt
        bcs ok
        lda #$40
        jsr new_fmt
        lda cellbuf+2           ; not marked to run on (as SynCalc)
        and #$EF
        sta cellbuf+2
        ldx #0
c       lda LBUF+1,x
        sta cellbuf+REC_HDR,x
        inx
        cpx n
        bne c
        stx cellbuf+3
        lda #0
        ldx #5
z       sta cellbuf+4,x
        dex
        bpl z
        jmp cell_put
ok      clc
        rts
n       dta 0
.endp

; rline: the next line -> LBUF, ll (EOL not kept). C set = end of file
.proc rline
        lda #0
        sta ll
l       jsr rbyte
        bcs e
        cmp #$9B
        beq x
        cmp #$0A                ; (a file from elsewhere: CR LF)
        beq x
        cmp #$0D
        beq l
        ldx ll
        cpx #120
        bcs l
        sta LBUF,x
        inc ll
        bne l
x       clc
        rts
e       lda ll                  ; a last line without EOL still counts
        beq e2
        clc
        rts
e2      sec
        rts
.endp
ll      dta 0

; ===========================================================================
; Save text
.proc do_st
        lda #8
        jsr dopen
        jmi err
        lda #0                  ; (printing small: its code first)
        jsr pcode
        lda heads
        beq rows
        lda #' '                ; the column letters, centred
        jsr wbyte
        jsr wbyte
        jsr wbyte
        lda dc1
        sta c
hl      ldx c
        lda colw,x
        sta w
        txa
        jsr colname
        lda w
        sec
        sbc cn_len
        bcs h1
        lda #0
h1      pha
        lsr @
        sta pre
        pla                     ; what is left after the letters
        sec
        sbc pre
        sta rest
        jsr dspaces
        ldx #0
hc      stx t
        cpx cn_len
        beq hs
        lda cn_buf,x
        jsr int_asc
        jsr wbyte
        ldx t
        inx
        bne hc
hs      lda rest                ; the rest of the column
        sta pre
        jsr dspaces
hn      lda c
        cmp dc2
        beq he
        inc c
        bne hl
he      lda #$9B
        jsr wbyte
rows    lda dr1
        sta r
rl      lda heads               ; the row number, 3 wide
        beq cells
        ldx r
        inx
        stx NUM
        lda #0
        sta NUM+1
        jsr num_dec
        lda #3
        sec
        sbc dlen
        sta pre
        jsr dspaces
        ldx #0
rd      stx t
        lda dbuf,x
        jsr int_asc
        jsr wbyte
        ldx t
        inx
        cpx dlen
        bne rd
cells   lda r                   ; a row with nothing in the range: just its
        sta st_r                ; number (as SynCalc)
        lda dc1
        sta st_c
ex      jsr cell_exists
        bne some
        lda st_c
        cmp dc2
        beq ln_
        inc st_c
        bne ex
ln_     jmp ln
some    lda dc1                 ; as many columns as fit in 80 at a time
        sta c
ch      ldx #0
        stx x80
cf      ldy c
        lda x80
        clc
        adc colw,y
        bcs cd
        cmp #SCR_COLS+1
        bcs cd
        pha
        lda x80
        sta vis_x,x
        lda colw,y
        sta vis_w,x
        tya
        sta vis_c,x
        pla
        sta x80
        inx
        lda c
        cmp dc2
        beq cd1
        inc c
        bne cf
cd1     inc c                   ; (the last one is in)
cd      stx vis_n
        lda #0
        sta vis_t
        lda #SCR_BANK
        jsr vbxe_bank
        lda #DROW
        sta CUR_ROW
        lda #ATTR_CELL
        sta CUR_ATTR
        lda #0
        ldx x80
        jsr scr_span
        lda r
        sta rc_r
        jsr draw_row_cells
        jsr fills               ; " >>>>" and " EEEE" as SynCalc writes them
        lda #DROW               ; read the row back
        sta CUR_ROW
        lda #0
        sta CUR_COL
        jsr scr_at
        lda PTR
        sta rp_
        lda PTR+1
        sta rp_+1
        ldx #0
rb      stx t
        cpx x80
        beq rbe
        txa
        asl @
        tay
        lda (rp_),y
        jsr int_asc
        jsr wbyte
        ldx t
        inx
        bne rb
rbe     lda c                   ; more columns?
        beq ln                  ; (wrapped past 255: done)
        cmp dc2
        jeq ch
        jcc ch
ln      lda #$9B
        jsr wbyte
        lda r
        cmp dr2
        beq end
        inc r
        jmp rl
end     lda #2                  ; (printing small: back to normal)
        jsr pcode
        jsr dclose
        sty est
        php
        inc wchg                ; (the column tables back as they were)
        jsr view_draw
        plp
        bpl ok
        ldy est
        jmp derr
ok      lda dsub
        cmp #3
        beq pr
        ldx #<s_tsav
        lda #>s_tsav
        jmp with_name
pr      ldx #<s_prt             ; (printed)
        lda #>s_prt
        jmp status_msg
err     jmp derr
c       dta 0
r       dta 0
w       dta 0
pre     dta 0
t       dta 0
x80     dta 0
est     dta 0
rest    dta 0
.endp
rp_     = TMP+2                 ; (zero page pointer)

; pcode: printing small (Print, size S): the printer's code to start (A=0) or
; end (A=2) condensed print. Epson: SI / DC2. Atari (XMM801, 825): Esc 20 /
; Esc 19 (on those SI is underline).
.proc pcode
        ldx dsub
        cpx #3
        bcc x
        ldx dop
        cpx #'S'
        bne x
        ldx prn_atari
        beq e
        clc
        adc #4
e       tax
        lda codes,x
        jsr wbyte
        lda codes+1,x
        beq x
        jmp wbyte
x       rts
codes   dta $0F, 0, $12, 0, $1B, $14, $1B, $13
.endp

; ===========================================================================
; Print the contents: one line for each cell in the range that holds
; something, row by row: its address, then what was typed (as the entry line
; shows it)
.proc do_pc
        lda #8
        jsr dopen
        jmi err
        lda #0                  ; small print: its code first
        jsr pcode
        lda dr1
        sta r
rl      lda dc1
        sta c
cl      lda c
        sta st_c
        lda r
        sta st_r
        jsr cell_get
        jcs nx
        lda cellbuf
        and #$C0
        jeq nx
        lda c                   ; the address, then spaces to column 7
        jsr colname
        ldx #0
ca      stx t
        lda cn_buf,x
        jsr int_asc
        jsr wbyte
        ldx t
        inx
        cpx cn_len
        bne ca
        ldx r
        inx
        stx NUM
        lda #0
        sta NUM+1
        jsr num_dec
        ldx #0
ra      stx t
        lda dbuf,x
        jsr int_asc
        jsr wbyte
        ldx t
        inx
        cpx dlen
        bne ra
        lda #6
        sec
        sbc cn_len
        sec
        sbc dlen
        sta do_st.pre
        jsr dspaces
        lda cur_c               ; what was typed (references are shown from
        pha                     ; the cell itself, as the entry line does)
        lda cur_r
        pha
        lda c
        sta cur_c
        lda r
        sta cur_r
        jsr cell_text
        pla
        sta cur_r
        pla
        sta cur_c
        ldx #0
tx      stx t
        cpx elen
        beq te
        lda ebuf,x
        jsr wbyte
        ldx t
        inx
        bne tx
te      lda #$9B
        jsr wbyte
nx      lda c
        cmp dc2
        beq rn
        inc c
        jmp cl
rn      lda r
        cmp dr2
        beq end
        inc r
        jmp rl
end     lda #2                  ; and back to normal
        jsr pcode
        jsr dclose
        bmi err
        ldx #<s_prt
        lda #>s_prt
        jmp status_msg
err     jmp derr
c       dta 0
r       dta 0
t       dta 0
.endp

; dspaces: pre spaces to the file
.proc dspaces
        lda do_st.pre
        beq x
s       lda #' '
        jsr wbyte
        dec do_st.pre
        bne s
x       rts
.endp

; fills: on the drawn row, a cell that is all '>' or all 'E' starts with a space
.proc fills
        ldx #0
l       cpx vis_n
        beq x
        stx k
        lda vis_w,x
        cmp #2
        bcc nx
        sta w
        lda vis_x,x
        sta CUR_COL
        lda #DROW
        sta CUR_ROW
        jsr scr_at
        ldy #0
        lda (PTR),y
        cmp #$1E                ; internal '>'
        beq f
        cmp #$25                ; internal 'E'
        bne nx
f       sta ch
        ldx w
        ldy #0
c       lda (PTR),y
        cmp ch
        bne nx
        iny
        iny
        dex
        bne c
        ldy #0                  ; all of it: the first becomes a space
        tya
        sta (PTR),y
nx      ldx k
        inx
        bne l
x       rts
k       dta 0
w       dta 0
ch      dta 0
.endp

; int_asc: screen code A -> ATASCII (inverse kept)
.proc int_asc
        pha
        and #$80
        sta inv
        pla
        and #$7F
        cmp #$40
        bcs a1
        adc #$20                ; $00-$3F: space .. ?
        bne o
a1      cmp #$60
        bcs o
        sec
        sbc #$40                ; $40-$5F: control characters
o       ora inv
        rts
inv     dta 0
.endp

; ===========================================================================
; file I/O on channel 1, through a 256-byte buffer

; rbyte: the next byte of the file -> A. C set = end of file
.proc rbyte
        ldx rp
        cpx rn
        bcc g
        lda eof
        bne e
        ldx #$10                ; the next 128
        lda #<IOB
        sta ICBAL,x
        lda #>IOB
        sta ICBAH,x
        lda #128
        sta ICBLL,x
        lda #0
        sta ICBLH,x
        lda #CIO_GETCHR
        jsr dcio
        bpl r
        inc eof                 ; (end of file, or an error: what came is used)
r       ldx #$10
        lda ICBLL,x
        sta rn
        beq e
        ldx #0
g       lda IOB,x
        inx
        stx rp
        clc
        rts
e       sec
        rts
.endp
rp      dta 0
rn      dta 0
eof     dta 0

; derr: a disk error (Y) as a message
.proc derr
        inc wchg
        sty st
        jsr view_draw
        ldy st
        cpy #170
        bne p1
        ldx #<s_nf4
        lda #>s_nf4
        jmp status_msg
p1      sty NUM
        lda #0
        sta NUM+1
        jsr num_dec
        ldy #0
        lda dsub                ; (the printer, or the disk)
        cmp #3
        bcc p2
        ldy #s_perr-s_der4
p2      ldx #0
c       lda s_der4,y
        iny
        cmp #$FF
        beq d
        sta mbuf,x
        inx
        bne c
d       ldy #0
dd      lda dbuf,y
        sta mbuf,x
        inx
        iny
        cpy dlen
        bne dd
        lda #$FF
        sta mbuf,x
        ldx #<mbuf
        lda #>mbuf
        jmp status_msg
st      dta 0
.endp
mbuf    .ds 24

; (the dialogs sel_txt4, cell_put4, ib4, ask_rng4, pick4 and the CIO call
; dcio are in the main program: src/dlgres.asm)

k_tab4
k_ord   dta c'RC',0
k_op    dta c'O0+-*/',0
k_pt    dta c'WC',0
k_ps    dta c'NS',0

yc1     dta 0                   ; (this order)
yc2     dta 0
yr1     dta 0
yr2     dta 0

s_ord   dta d'Order: ',$FE,d'R By columns (as SynCalc)  ',$FE,d'C By rows',$FF
s_op    dta d'Load as: ',$FE,d'O Overlay ',$FE,d'+ Add ',$FE,d'- Sub ',$FE,d'* Mult ',$FE,d'/ Div',$FF
s_dat   dta d'Put the data at which cell?',$FF
s_drng  dta d'Save which cells as DIF? (A1:D10)',$FF
s_trng  dta d'Save which cells as text? (A1:D10)',$FF
s_dsav  dta d'Saved the data as ',$FF
s_tsav  dta d'Saved the text as ',$FF
s_dload dta d'Loaded data from ',$FF
s_dwork dta d'Working... ',$FF
s_nf4   dta d'File not found',$FF
s_der4  dta d'Disk error ',$FF
s_perr  dta d'Printer error ',$FF
s_prt   dta d'Printed',$FF
s_ptype dta d'Print: ',$FE,d'W The worksheet (as on screen)  ',$FE,d'C The contents',$FF
s_prng  dta d'Print which cells? (A1:D10)',$FF
s_psize dta d'Print size: ',$FE,d'N Normal   ',$FE,d'S Small (condensed)',$FF
s_pdev  dta c'P:',$9B

h1      dta c'TABLE',$9B,c'0,1',$9B,c'""',$9B,c'VECTORS',$9B,c'0,',0
h2      dta c'""',$9B,c'TUPLES',$9B,c'0,',0
h3      dta c'""',$9B,c'DATA',$9B,c'0,0',$9B,c'""',$9B,0
s_bot   dta c'-1,0',$9B,c'BOT',$9B,0
s_eod   dta c'-1,0',$9B
s_eodw  dta c'EOD',0
s_num   dta c'0,',0
s_v     dta c'V',0
s_vl    dta c'V',$9B,0
s_zero  dta c'0,0',$9B,c'V',$9B,0
s_str   dta c'1,0',$9B,c'"',0
s_dblank dta c'1,0',$9B,c'""',$9B,0
s_data  dta c'DATA',0
