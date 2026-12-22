; ---------------------------------------------------------------------------
; pick.asm - overlay OV_PICK (milestone 8): the file picker, for File > Load
; and Save (and the /LDW, /LRW commands).
;
; The box lists the directory: subdirectories (shown NAME>, with "< up" to
; go back) and files (.SC to load or save), read from DOS's directory
; listing: MyDOS / DOS 2 lines ("  NAME    EXT 012", ":NAME" for a
; subdirectory) and SpartaDOS X lines (short form, an inverse DIR for a
; subdirectory; the long form with <DIR> is understood too). Other lines
; (free sectors, volume) are skipped.
; Paths use > (both DOSes take it): D1:GAMES>OLD>FILE.SC. Going up drops the
; last directory; from where SpartaDOS X started, it adds < (its parent).
; Ctrl + arrows or a click choose an entry; its name goes to the Name line,
; which can also be typed. Return (or a second click) takes it: a name
; ending in : > or < (D2:, GAMES>) lists that directory instead.
; Ctrl+D deletes and Ctrl+R renames the file on the Name line, in the box;
; Ctrl+D on a folder (NAME>) removes it if it is empty, and Ctrl+N makes a
; new folder in the directory listed (XIO 42; removing: SpartaDOS X XIO 43,
; MyDOS XIO 33, which is why the picker checks it is empty first).
; Load and Save go on in OV_FILE.
; ---------------------------------------------------------------------------

PK_ROWS = 11                    ; files per column
PK_COLS = 4
PK_MAX  = 64                    ; files kept
PK_LX   = 10                    ; first column of the list
PK_LY   = 6                     ; first row of the list
PK_CW   = 15                    ; list column width
PK_NY   = 18                    ; the Name line
PBUF    = savebuf               ; one directory line (no box is saved meanwhile)
names   = savebuf+64            ; the files, 12 bytes each (only while the box is up)

; x_pick: pk_mode 0 load, 1 save, 2 delete, 3 rename, 4 load DIF,
; 5 save DIF, 6 save text, 7 save CSV.
; C clear = fname is set and the caller goes on; C set = done or cancelled
.proc x_pick
        ldx pk_mode             ; the file type: .SC, .DIF or .TXT
        lda mode_xt,x
        bmi kt                  ; (delete / rename: as asked)
        sta pk_xt
kt        ldx fn_len              ; the Name line starts as last time (or D1:)
        bne cp
        ldx #2
d1      lda s_dd1,x
        sta ibuf,x
        dex
        bpl d1
        lda #3
        sta ilen
        bne dv
cp      stx ilen
c       dex
        bmi dv
        lda fn_txt,x
        sta ibuf,x
        jmp c
dv      jsr dir_of
rd      jsr read_dir
        lda #$FF
        sta sel
        lda #0
        sta top
        jsr draw_box
        jsr ptr_show
lp      jsr mouse_poll
        lda m_moved
        beq b
        jsr ptr_hide
        jsr ptr_show
b       lda m_down
        beq k
        jsr hit
        bcs k
        cmp sel
        jeq ret                 ; a second click on it: take it (or go in)
        sta sel
        jsr chosen
        jmp lp
k       lda kq_n                ; (a / command answers it)
        bne kq
        lda CH
        cmp #$FF
        beq lp
kq      jsr getkey
        cmp #$1C
        jeq esc
        cmp #$0C
        beq ret
        cmp #$34
        beq bs
        cmp #$76
        beq clr
        cmp #$BA                ; Ctrl+D: delete the file on the Name line
        jeq kdel
        cmp #$A8                ; Ctrl+R: rename it
        jeq kren
        cmp #$A3                ; Ctrl+N: a new folder
        jeq knew
        ldx #3
ar      cmp arrows,x
        beq mv
        dex
        bpl ar
        jsr key_ascii
        bcs lp
        jsr upper
        ldx ilen
        cpx #ILEN_MAX
        bcs lp
        sta ibuf,x
        inc ilen
        jmp ed
bs      lda ilen
        jeq lp
        dec ilen
        jmp ed
clr     lda #0
        sta ilen
ed      jsr ptr_hide
        jsr draw_name
        jsr ptr_show
        jmp lp
ret     ldx ilen
        jeq lp
        lda ibuf-1,x            ; D2:, GAMES>, <: list that directory
        jsr is_sep
        bne ok
        jsr ptr_hide
        jsr dir_of
        jmp rd
mv      lda n                   ; move the choice (none yet: the first file)
        jeq lp
        lda sel
        bpl m1
        lda #0
        beq set
m1      cpx #0
        bne m2
        cmp #PK_ROWS            ; left: a column back
        bcc lp_
        sbc #PK_ROWS
        bcs set
m2      cpx #1
        bne m3
        adc #PK_ROWS-1          ; right: a column on (C set)
        bne lim
m3      cpx #2
        bne m4
        tax                     ; up
        beq lp_
        dex
        txa
        bcs set
m4      clc                     ; down
        adc #1
lim     cmp n
        bcs lp_
set     sta sel
        jsr chosen
lp_     jmp lp

ok      jsr ptr_hide
        jsr pk_close
        jsr mk_name
        lda pk_mode
        beq go                  ; load: on to the file overlay
        cmp #4
        beq go
        cmp #2
        beq del
        cmp #3
        beq ren
        jsr exists              ; save: over a file that is there?
        bcc go
        lda #<s_repl
        ldx #>s_repl
        jsr ask_yn
        bcs go
        sec                     ; no: not saved
        rts
go      clc
        rts
del     jsr do_del                  ; (/LDW, /LRW: one file, then done)
        sec
        rts
ren     jsr do_ren
        sec
        rts
esc     jsr ptr_hide
        jsr pk_close
        sec
        rts
kdel    jsr kfile               ; in the box: then list the directory again
        bcs kdir                ; (not a file: a folder?)
        jsr do_del
        jmp kx
kdir    jsr do_rmd
        jmp kx
knew    jsr ptr_hide
        jsr do_mkd
        jmp kx
kren    jsr kfile
        bcs kx
        jsr do_ren
kx      jsr ptr_hide
        ldx cdl                 ; the Name line: just the directory again
        stx ilen
kc      dex
        bmi kr
        lda cdir,x
        sta ibuf,x
        jmp kc
kr      jmp rd
.endp

; kfile: the Name line names a file (not a directory)? C set = no
.proc kfile
        ldx ilen
        beq no
        lda ibuf-1,x
        jsr is_sep
        beq no
        jsr ptr_hide
        jsr mk_name
        clc
        rts
no      sec
        rts
.endp

; do_del: delete fname, after asking
.proc do_del
        lda #<s_delq
        ldx #>s_delq
        jsr ask_yn
        bcc no
        lda #$21                ; DELETE
        jsr fcio
        bmi err
        ldx #<s_deld
        lda #>s_deld
        jmp with_name
err     jmp perr
no      rts
.endp

; do_ren: rename fname, asking for the new name
.proc do_ren
        lda #<s_newn            ; rename: the new name, offered the old one
        sta ask_p
        lda #>s_newn
        sta ask_p+1
        ldx #0                  ; (the part after the directory)
        ldy #0
r0      lda fname,x
        inx
        jsr is_sep
        bne r0a
        stx y0
r0a     cmp #$9B
        bne r0
        ldx y0
r1      lda fname,x
        cmp #$9B
        beq r2
        sta ibuf,y
        inx
        iny
        bne r1
r2      sty ilen
        stx at                  ; where the EOL is
        jsr ask
        bcs no
        lda ilen
        beq no
        ldx at                  ; fname = Dn:PATH>OLD.SC,NEW.SC
        lda #','
        sta fname,x
        inx
        jsr add_name
        lda #$20                ; RENAME
        jsr fcio
        bmi err
        ldx #<s_rend
        lda #>s_rend
        jmp with_name
err     jmp perr
no      rts
at      dta 0
y0      dta 0
.endp
;do_rmd: the Name line is a folder (NAME>): remove it if it is empty,
; after asking; cdir is then the directory it was in
.proc do_rmd
        ldx ilen
        lda ibuf-1,x
        cmp #'>'
        bne x
        jsr ptr_hide
        ldx ilen                ; fname = the Name line without the >
        dex
        lda #$9B
f0      sta fname,x
        dex
        bmi f1
        lda ibuf,x
        jmp f0
f1      jsr dir_of              ; list it, every file
        lda pk_mode
        pha
        lda #2
        sta pk_mode
        jsr read_dir
        pla
        sta pk_mode
        dec ilen                ; cdir: the directory it is in
        jsr dir_of
        ldy rd_st
        bmi err
        lda n                   ; only "< up": empty
        cmp #2
        bcs full
        lda #<s_rdq
        ldx #>s_rdq
        jsr ask_yn
        bcc x
        lda #$21                ; MyDOS: DELETE
        ldx $0700
        cpx #'S'
        bne dl
        lda #43                 ; SpartaDOS X: RMDIR
dl      jsr fcio
        bmi err
        ldx #<s_deld
        lda #>s_deld
        jmp with_name
full    ldx #<s_nemp
        lda #>s_nemp
        jmp status_msg
err     jmp perr
x       rts
.endp

; do_mkd: a new folder in the directory listed, asking its name
.proc do_mkd
        lda #<s_newf
        sta ask_p
        lda #>s_newf
        sta ask_p+1
        lda #0
        sta ilen
        jsr ask
        bcs no
        ldy ilen
        beq no
        ldx #0                  ; fname = cdir + the name
c       cpx cdl
        beq c1
        lda cdir,x
        sta fname,x
        inx
        bne c
c1      ldy #0
c2      lda ibuf,y
        sta fname,x
        inx
        iny
        cpy ilen
        bne c2
        lda #$9B
        sta fname,x
        lda #42                 ; MKDIR (both DOSes)
        jsr fcio
        bmi err
        ldx #<s_made
        lda #>s_made
        jmp with_name
err     jmp perr
no      rts
.endp
arrows  dta $86, $87, $8E, $8F  ; Ctrl + left right up down

; pk_close: the sheet back where the box was
pk_close   inc wchg
        jmp view_draw

; chosen: the Name line = the drive and file sel; redraw
.proc chosen
        jsr ptr_hide
        jsr ent_ptr             ; (uses X)
        ldx #0
d       cpx cdl
        beq d2
        lda cdir,x
        sta ibuf,x
        inx
        bne d
d2      ldy #0
c       lda (TMP),y
        beq e
        sta ibuf,x
        inx
        cmp #'<'                ; "< up": just the <
        beq e
        iny
        cpy #12
        bne c
e       stx ilen
        lda sel                 ; scroll the list to show it
        cmp top
        bcs s1
        jsr col0
        sta top
s1      lda top
        clc
        adc #PK_ROWS*PK_COLS
        cmp sel
        beq s2
        bcs s3
s2      lda sel
        jsr col0
        sec
        sbc #PK_ROWS*(PK_COLS-1)
        sta top
s3      jsr draw_list
        jsr draw_name
        jmp ptr_show
.endp

; col0: A -> the first entry of its column (A - A mod 12)
.proc col0
        sta t
l       cmp #PK_ROWS
        bcc d
        sbc #PK_ROWS
        bcs l
d       sta r
        lda t
        sec
        sbc r
        rts
t       dta 0
r       dta 0
.endp

; ent_ptr: TMP -> name of entry sel
ent_ptr lda sel
; ent_a: TMP -> name of entry A (12 bytes each)
.proc ent_a
        sta TMP
        lda #0
        sta TMP+1
        asl TMP                 ; *4
        rol TMP+1
        asl TMP
        rol TMP+1
        lda TMP                 ; *12 = *4 * 3
        ldx TMP+1
        asl TMP
        rol TMP+1
        clc
        adc TMP
        sta TMP
        txa
        adc TMP+1
        sta TMP+1
        lda TMP
        clc
        adc #<names
        sta TMP
        lda TMP+1
        adc #>names
        sta TMP+1
        rts
.endp

; hit: the entry under the pointer -> A. C set = none
.proc hit
        lda my
        sec
        sbc #PK_LY
        bcc no
        cmp #PK_ROWS
        bcs no
        sta r
        lda mx
        sec
        sbc #PK_LX
        bcc no
        ldx #0
l       cmp #PK_CW
        bcc in
        sbc #PK_CW
        inx
        cpx #PK_COLS
        bne l
        beq no
in      cmp #12
        bcs no
        lda r
        clc
        adc top
c       dex
        bmi e
        adc #PK_ROWS
        bcc c
e       cmp n
        bcs no
        clc
        rts
no      sec
        rts
r       dta 0
.endp

;is_sep: Z set if A is : > or <
is_sep  cmp #':'
        beq is1
        cmp #'>'
        beq is1
        cmp #'<'
is1     rts

; dir_of: cdir = the directory part of the Name line (up to its last : > <;
; D1: if there is no device), then tidied: GAMES>< is the directory above
; GAMES; MyDOS cannot go above the top.
.proc dir_of
        ldx #0                  ; is there a device?
f       cpx ilen
        beq dflt
        lda ibuf,x
        inx
        cmp #':'
        bne f
        ldx ilen                ; the last separator
l       dex
        lda ibuf,x
        jsr is_sep
        bne l
        inx
        stx cdl
c       dex
        bmi t
        lda ibuf,x
        sta cdir,x
        jmp c
dflt    ldx #2
d       lda s_dd1,x
        sta cdir,x
        dex
        bpl d
        lda #3
        sta cdl
t       ldx cdl                 ; ends in < ?
        lda cdir-1,x
        cmp #'<'
        bne x
        lda cdir-2,x
        cmp #'>'
        bne top_
        dex                     ; NAME>< : drop the < and NAME>
        dex
u       lda cdir-1,x
        jsr is_sep
        beq u2
        dex
        bne u
u2      stx cdl
x       rts
top_    lda $0700               ; at the start: SpartaDOS X ('S') keeps the <
        cmp #'S'
        beq x
        dec cdl                 ; MyDOS: there is nothing above
        rts
.endp

; read_dir: the directory of drv into names, n
.proc read_dir
        lda #0
        sta n
        ldy #0                  ; spec = the directory, *.*
s       cpy cdl
        beq s1
        lda cdir,y
        sta spec,y
        iny
        bne s
s1      lda cdl                 ; below the top, or SpartaDOS X: "< up" first
        cmp #4
        bcs up
        lda $0700
        cmp #'S'
        bne s3
up      lda #0
        jsr ent_a
        ldy #0
uc      lda s_up,y
        sta (TMP),y
        iny
        cpy #5
        bne uc
        inc n
        ldy cdl
s3      ldx #0
s2      lda pat_all,x
        sta spec,y
        iny
        inx
        cmp #$9B
        bne s2
        lda #CIO_CLOSE
        jsr pcio
        ldx #$10
        lda #<spec
        sta ICBAL,x
        lda #>spec
        sta ICBAH,x
        lda #6                  ; directory
        sta ICAX1,x
        lda #$80                ; (SpartaDOS X: the short form)
        sta ICAX2,x
        lda #CIO_OPEN
        jsr pcio
        sty rd_st
        bmi cl
ln      ldx #$10
        lda #<PBUF
        sta ICBAL,x
        lda #>PBUF
        sta ICBAH,x
        lda #64
        sta ICBLL,x
        lda #0
        sta ICBLH,x
        lda #5                  ; GET RECORD
        jsr pcio
        bmi cl
        jsr parse
        lda n
        cmp #PK_MAX
        bcc ln
cl      lda #CIO_CLOSE
        jmp pcio
.endp

; parse: a directory line in PBUF -> a new entry (NAME.EXT) if it is a file
.proc parse
        lda #0
        sta isd
        ldx #0
sk      lda PBUF,x              ; past spaces and the lock mark
        cmp #' '
        beq s1
        cmp #'*'
        beq s1
        cmp #':'                ; MyDOS: a subdirectory
        bne nm
        inc isd
s1      inx
        cpx #20
        bne sk
        rts
nm      ldy #0                  ; the name: a letter first
        jsr letr
        jcs no
n1      sta nb,y
        iny
        inx
        lda PBUF,x
        jsr alnum
        bcs n2
        cpy #8
        bcc n1
n2      sty nl
        jsr spaces
        stx t1                  ; first word after the name
        lda PBUF,x
        cmp #'<'                ; SDX long form: <DIR>
        beq dir
        cmp #$C4                ; SDX short form: DIR in inverse
        bne wd
        lda PBUF+1,x
        cmp #$C9
        bne wd
dir     inc isd
        lda #0
        sta l1
        beq ext
wd      ldy #0
w1      lda PBUF,x
        jsr alnum
        bcs w2
        inx
        iny
        cpy #6
        bcc w1
w2      sty l1
        tya
        jeq no
        jsr spaces
        lda PBUF,x              ; is another number next?
        jsr digit
        bcc ext                 ; yes: the first word was the extension
        ldx t1                  ; no: the first word must be the size
        ldy l1
d       lda PBUF,x
        jsr digit
        jcs no
        inx
        dey
        bne d
        lda #0
        sta l1                  ; (no extension)
ext     lda l1
        cmp #4
        bcs no
        lda isd                 ; files: only those of the type wanted
        bne keep                ; (delete / rename: every file)
        lda pk_mode
        cmp #2
        beq keep
        cmp #3
        beq keep
        ldy pk_xt
        lda xt_len,y
        cmp l1
        bne no
        lda xt_off,y
        tay
        ldx t1
xc      lda xt_txt+1,y          ; (past the dot)
        beq keep
        cmp PBUF,x
        bne no
        inx
        iny
        bne xc
keep    lda n                   ; the entry: NAME.EXT (NAME> for a
        jsr ent_a               ; directory), zeros after
        ldy #11
        lda #0
z       sta (TMP),y
        dey
        bpl z
        ldy #0
c       lda nb,y
        sta (TMP),y
        iny
        cpy nl
        bne c
        lda isd
        beq fl
        lda #'>'
        sta (TMP),y
        bne addn
fl      lda l1
        beq addn
        lda #'.'
        sta (TMP),y
        iny
        ldx t1
e       lda PBUF,x
        sta (TMP),y
        inx
        iny
        dec l1
        bne e
addn    inc n
no      rts
t1      dta 0
l1      dta 0
nl      dta 0
isd     dta 0
.endp
nb      .ds 8

spaces  lda PBUF,x
        cmp #' '
        bne sp1
        inx
        bne spaces
sp1     rts
; letr / digit / alnum: C clear = A is one
letr    cmp #'A'
        bcc no1
        cmp #'Z'+1
        rts                     ; (C set = above Z)
no1     sec
        rts
digit   cmp #'0'
        bcc no1
        cmp #'9'+1
        rts
alnum   jsr letr
        bcc yes1
        cmp #'_'
        beq yes1
        jmp digit
yes1    clc
        rts

; draw_box: the whole box
.proc draw_box
        jsr ptr_hide
        lda #SCR_BANK
        jsr vbxe_bank
        lda #8
        sta rx
        lda #3
        sta ry
        lda #64
        sta rw
        lda #19
        sta rh
        lda #ATTR_MENU
        sta CUR_ATTR
        jsr box
        lda #4
        sta CUR_ROW
        lda #10
        sta CUR_COL
        lda pk_mode
        asl @
        tax
        lda prompts+1,x
        pha
        lda prompts,x
        tax
        pla
        jsr scr_print
        lda #19
        sta CUR_ROW
        lda #10
        sta CUR_COL
        ldx #<s_hint
        lda #>s_hint
        jsr scr_print
        lda #20
        sta CUR_ROW
        lda #10
        sta CUR_COL
        ldx #<s_hint2
        lda #>s_hint2
        jsr scr_print
        jsr draw_list
        jmp draw_name
.endp

; draw_list: "Files on Dn:" and the names, the chosen one highlighted
.proc draw_list
        lda #SCR_BANK
        jsr vbxe_bank
        lda #ATTR_MENU
        sta CUR_ATTR
        lda #5
        sta CUR_ROW
        lda #10
        sta CUR_COL
        ldx #<s_fon
        lda #>s_fon
        jsr scr_print
        ldx #0
dv      stx j
        cpx cdl
        bcs dv2
        lda cdir,x
        jsr ascii_int
        jmp dv3
dv2     lda #0                  ; (spaces after it)
dv3     jsr scr_char
        ldx j
        inx
        cpx #50
        bne dv
        lda #0
        sta i
l       lda i
        cmp #PK_ROWS*PK_COLS
        beq more
        ldx #0                  ; row i mod 12, column i div 12
        lda i
cd      cmp #PK_ROWS
        bcc cr
        sbc #PK_ROWS
        inx
        bne cd
cr      clc
        adc #PK_LY
        sta CUR_ROW
        lda #PK_LX
cx      dex
        bmi cs
        clc
        adc #PK_CW
        bne cx
cs      sta CUR_COL
        lda i
        clc
        adc top
        sta e
        ldx #ATTR_MENU
        cmp sel
        bne at
        ldx #ATTR_MENUSEL
at      stx CUR_ATTR
        ldy #0
        lda e
        cmp n
        bcs blank
        jsr ent_a
ch      lda (TMP),y
        beq blank
        jsr ascii_int
        sty j
        jsr scr_char
        ldy j
        iny
        cpy #12
        bne ch
        beq nx
blank   sty j                   ; the rest of the 12 as spaces
        cpy #12
        beq nx
        lda #0
        jsr scr_char
        ldy j
        iny
        bne blank
nx      inc i
        bne l
more    lda #ATTR_MENU          ; nothing, or more than fits
        sta CUR_ATTR
        lda #PK_LY+PK_ROWS
        sta CUR_ROW
        lda #PK_LX
        sta CUR_COL
        lda n
        bne m1
        ldx #<s_none
        lda #>s_none
        jmp scr_print
m1      lda top
        clc
        adc #PK_ROWS*PK_COLS
        bcs bl
        cmp n
        bcs bl
        ldx #<s_more
        lda #>s_more
        jmp scr_print
bl      ldx #<s_blank
        lda #>s_blank
        jmp scr_print
i       dta 0
j       dta 0
e       dta 0
.endp

; draw_name: the Name line, with a cursor
.proc draw_name
        lda #SCR_BANK
        jsr vbxe_bank
        lda #ATTR_MENU
        sta CUR_ATTR
        lda #PK_NY
        sta CUR_ROW
        lda #10
        sta CUR_COL
        ldx #<s_name
        lda #>s_name
        jsr scr_print
        lda #ATTR_ENTRY
        sta CUR_ATTR
        ldx #0
l       stx i
        cpx ilen
        bcs sp
        lda ibuf,x
        jsr ascii_int
        jmp pr
sp      lda #0
        cpx ilen
        bne pr
        lda #$80
pr      jsr scr_char
        ldx i
        inx
        cpx #ILEN_MAX+1
        bne l
        rts
i       dta 0
.endp

; mk_name: remember the Name line (fn_txt) and make fname: [D1:]name[.SC]
.proc mk_name
        lda ilen
        sta fn_len
        tax
c       dex
        bmi m
        lda ibuf,x
        sta fn_txt,x
        jmp c
m       ldx #0
f       cpx ilen                ; a device given?
        beq nod
        lda ibuf,x
        inx
        cmp #':'
        bne f
        ldx #0
        beq add
nod     ldx #0                  ; no device: in the directory listed
d       lda cdir,x
        sta fname,x
        inx
        cpx cdl
        bne d
add     jmp add_name
.endp

; add_name: ibuf (from its start) to fname at X, .SC added if there is no
; dot after the device, then EOL
.proc add_name
        ldy #0
        sty dot
l       cpy ilen
        beq e
        lda ibuf,y
        jsr is_sep              ; a dot in a directory name does not count
        bne n1
        pha
        lda #0
        sta dot
        pla
n1      cmp #'.'
        bne n2
        inc dot
n2      sta fname,x
        inx
        iny
        bne l
e       lda dot
        bne eol
        ldy pk_xt               ; .SC, .DIF or .TXT
        lda xt_off,y
        tay
ex      lda xt_txt,y
        beq eol
        sta fname,x
        inx
        iny
        bne ex
eol     lda #$9B
        sta fname,x
        rts
dot     dta 0
.endp

; exists: is there a file called fname? C set = yes
.proc exists
        lda #CIO_CLOSE
        jsr pcio
        ldx #$10
        lda #<fname
        sta ICBAL,x
        lda #>fname
        sta ICBAH,x
        lda #4
        sta ICAX1,x
        lda #0
        sta ICAX2,x
        lda #CIO_OPEN
        jsr pcio
        php
        lda #CIO_CLOSE
        jsr pcio
        plp
        bmi no
        sec
        rts
no      clc
        rts
.endp

; fcio: command A on fname (rename, delete), channel 1
.proc fcio
        pha
        lda #CIO_CLOSE
        jsr pcio
        ldx #$10
        lda #<fname
        sta ICBAL,x
        lda #>fname
        sta ICBAH,x
        lda #0
        sta ICAX1,x
        sta ICAX2,x
        pla
.endp
; pcio: CIO command A on channel 1, interrupts and the window off meanwhile
.proc pcio
        ldx #$10
        sta ICCOM,x
        jsr io_off
        ldx #$10
        jsr CIOV
        sty st
        jsr io_on
        ldy st
        rts
st      dta 0
.endp

; ask_yn: Yes / No box: line A lo / X hi, then fname. C set = yes
.proc ask_yn
        sta cq1
        stx cq1+1
        jsr pk_len
        sta cq1c
        ldx #0                  ; fname in screen codes
l       lda fname,x
        cmp #$9B
        beq e
        jsr ascii_int
        sta qbuf,x
        inx
        cpx #30
        bne l
e       lda #$FF
        sta qbuf,x
        lda #<qbuf
        ldx #>qbuf
        sta cq2
        stx cq2+1
        jsr pk_len
        sta cq2c
        jmp confirm_quit
.endp
; strlen: the string just set (cq1 or cq2: the one at SRC... ) -> its
; starting column, centred on column 40
.proc pk_len
        stx SRC+1               ; (A lo / X hi of the string)
        sta SRC
        ldy #0
l       lda (SRC),y
        cmp #$FF
        beq e
        iny
        bne l
e       tya
        lsr @
        eor #$FF
        sec
        adc #40
        rts
.endp
qbuf    = savebuf+832+ILEN_MAX+ILEN_MAX+5  ; 32 bytes (savebuf+832 on: past the names;
                                ; the boxes saved meanwhile are smaller)

; perr: a disk error (status in Y) as a message
.proc perr
        cpy #170
        bne p1
        ldx #<s_nf
        lda #>s_nf
        jmp status_msg
p1      cpy #167
        bne p2
        ldx #<s_lock
        lda #>s_lock
        jmp status_msg
p2      sty NUM
        lda #0
        sta NUM+1
        jsr num_dec
        ldx #0
c       lda s_der,x
        cmp #$FF
        beq d
        sta ebuf2,x
        inx
        bne c
d       ldy #0
dd      lda dbuf,y
        sta ebuf2,x
        inx
        iny
        cpy dlen
        bne dd
        lda #$FF
        sta ebuf2,x
        ldx #<ebuf2
        lda #>ebuf2
        jmp status_msg
.endp
ebuf2   = savebuf+832+ILEN_MAX+ILEN_MAX+5+32  ; 24 bytes

prompts dta a(s_pl), a(s_ps), a(s_pd), a(s_pr), a(s_pld), a(s_psd), a(s_pst), a(s_psc)
mode_xt dta 0, 0, $FF, $FF, 1, 1, 2, 3
xt_off  dta 0, 4, 9, 14
xt_len  dta 2, 3, 3, 3
xt_txt  dta c'.SC',0, c'.DIF',0, c'.TXT',0, c'.CSV',0
s_pld   dta d'Load which DIF file?',$FF
s_psd   dta d'Save the data (DIF) as:',$FF
s_pst   dta d'Save the text as:',$FF
s_psc   dta d'Save the CSV as:',$FF
s_pl    dta d'Load which SynCalc file?',$FF
s_ps    dta d'Save the sheet as:',$FF
s_pd    dta d'Delete which file?',$FF
s_pr    dta d'Rename which file?',$FF
s_fon   dta d'Files in ',$FF
s_up    dta c'< up',0          ; (the rest of the entry is not read)
s_name  dta d'Name: ',$FF
s_hint  dta $FD,d' Ctrl+arrows ',$FD,d' or click: Choose  ',$FD,d' Return ',$FD,d' OK  ',$FD,d' Esc ',$FD,d' Cancel',$FF
s_hint2 dta $FD,d' Ctrl+D ',$FD,d' Delete  ',$FD,d' Ctrl+R ',$FD,d' Rename  ',$FD,d' Ctrl+N ',$FD,d' New folder',$FF
s_none  dta d'No files (type a name, or D2: and Return)    ',$FF
s_more  dta d'More files: Ctrl+right                      ',$FF
s_blank dta d'                                            ',$FF
s_repl  dta d'Replace this file?',$FF
s_delq  dta d'Delete this file?',$FF
s_rdq   dta d'Delete this folder?',$FF
s_nemp  dta d'Folder not empty',$FF
s_newf  dta d'New folder name:',$FF
s_made  dta d'Created ',$FF
s_newn  dta d'New name:',$FF
s_deld  dta d'Deleted ',$FF
s_rend  dta d'Renamed ',$FF
s_nf    dta d'File not found',$FF
s_lock  dta d'File locked',$FF
s_der   dta d'Disk error ',$FF
s_dd1   dta c'D1:'
pat_all dta c'*.*',$9B

cdir    = savebuf+832           ; the directory listed: D1:GAMES> (ILEN_MAX)
cdl     dta 3
spec    = savebuf+832+ILEN_MAX  ; ILEN_MAX+5
rd_st   dta 0                   ; read_dir's OPEN status
n       dta 0                   ; files listed
sel     dta $FF                 ; the chosen one ($FF none)
top     dta 0                   ; first one shown
