; ---------------------------------------------------------------------------
; ovl.asm - overlays (milestone 7)
;
; Code only needed by one command (loading and saving, the speed test, and
; the milestone 7 commands) is kept in VBXE memory, one 4K bank per overlay
; from VRAM $08000, and copied to OVL ($9000-$9BFF) when its command runs.
; Each overlay is placed in VRAM as the program file loads: its segment
; loads at OVL, then an INI segment calls ov_store.
; Overlay code may call anything resident, but never another overlay.
; ---------------------------------------------------------------------------

OVL      = $9000
OVL_SIZE = $0C00                ; 3K: below the OS screen at $9C20 (BASIC on)
OV_BANK0 = 2                    ; VRAM $02000 (bank $0F: sort keys)

OV_FILE  = 0
OV_SPEED = 1
OV_CMD1  = 2
OV_CMD2  = 3
OV_CMD3  = 4
OV_EXP   = 5
OV_MENU  = 6
OV_PICK  = 7
OV_DATA  = 8
OV_HELP  = 9
OV_LBL   = 10
OV_INIT  = 12                   ; (bank OV_BANK0+12)
FPX_BANK = OV_BANK0+11          ; fp.asm, kept here while the program loads
FPX      = $9C40
        .if OV_BANK0+OV_INIT >= KEY_BANK
        .error 'overlays run into the sort keys'
        .endif

; ov_store: (INI, while loading) OVL -> VRAM bank of overlay A
.proc ov_store
        pha
        jsr vbxe_detect
        pla
        bcs x                   ; no VBXE: the program will say so
        clc
        adc #OV_BANK0
        pha
        ldy #VB_MEMAC_CTRL
        lda #(>WIN & $F0) | MEMAC_CPU | MEMAC_4K
        sta (VB),y
        pla
        jsr vbxe_bank
        lda #>OVL
        ldx #>WIN
        jsr ov_copy
        lda #0                  ; window off again until the program runs
        ldy #VB_MEMAC_BANK
        sta (VB),y
        ldy #VB_MEMAC_CTRL
        sta (VB),y
x       rts
.endp

; fpx_store: (INI) fp.asm, just loaded at FPX, -> VRAM bank FPX_BANK
.proc fpx_store
        jsr vbxe_detect
        bcs x
        ldy #VB_MEMAC_CTRL
        lda #(>WIN & $F0) | MEMAC_CPU | MEMAC_4K
        sta (VB),y
        lda #FPX_BANK
        jsr vbxe_bank
        lda #>FPX
        ldx #>(WIN+(FPX&$0FFF))
        jsr fpx_copy
        lda #0
        ldy #VB_MEMAC_BANK
        sta (VB),y
        ldy #VB_MEMAC_CTRL
        sta (VB),y
x       rts
.endp

; fpx_load: (at the start) fp.asm back to FPX
.proc fpx_load
        lda #FPX_BANK
        jsr vbxe_bank
        lda #>(WIN+(FPX&$0FFF))
        ldx #>FPX
        jsr fpx_copy
        jmp map_screen
.endp

; fpx_copy: FPX..$9FFF-sized copy, page A+$40 -> page X+$40
.proc fpx_copy
        sta s+2
        stx d+2
        ldy #4
        ldx #<FPX
s       lda $FF00,x
d       sta $FF00,x
        inx
        bne s
        inc s+2
        inc d+2
        dey
        bne s
        rts
.endp

; ov_load: overlay A into OVL (if it is not there already)
.proc ov_load
        cmp cur_ov
        beq x
        sta cur_ov
        clc
        adc #OV_BANK0
        jsr vbxe_bank
        lda #>WIN
        ldx #>OVL
        jsr ov_copy
        jmp map_screen
x       rts
.endp
cur_ov  dta $FF

; ov_copy: 3K from page A to page X
.proc ov_copy
        sta s+2
        stx d+2
        ldy #>OVL_SIZE
        ldx #0
s       lda $FF00,x
d       sta $FF00,x
        inx
        bne s
        inc s+2
        inc d+2
        dey
        bne s
        rts
.endp

; INI routines, one per overlay
ovi_file  lda #OV_FILE
          jmp ov_store
ovi_speed lda #OV_SPEED
          jmp ov_store
ovi_cmd1  lda #OV_CMD1
          jmp ov_store
ovi_cmd2  lda #OV_CMD2
          jmp ov_store
ovi_cmd3  lda #OV_CMD3
          jmp ov_store
ovi_exp   lda #OV_EXP
          jmp ov_store
ovi_menu  lda #OV_MENU
          jmp ov_store
ovi_pick  lda #OV_PICK
          jmp ov_store
ovi_data  lda #OV_DATA
          jmp ov_store
ovi_help  lda #OV_HELP
          jmp ov_store
ovi_lbl   lda #OV_LBL
          jmp ov_store
ovi_init  lda #OV_INIT
          jmp ov_store

; Command > Use labels, and labels in an entry (OV_LBL)
act_ulab  lda #OV_LBL
          jsr ov_load
          jmp x_ulab
pt_key    pha                    ; point at a cell (A: 0-3 a direction, $FF pc_c/pc_r)
          lda #OV_LBL
          jsr ov_load
          pla
          jmp x_ptkey
lbl_sub   lda #OV_LBL
          jsr ov_load
          jmp x_lsub
lbl_on    dta 0
lbl_c     dta 0
lbl_r     dta 0

; Help > Keys, Options > Save settings, and the settings read at the start
act_keys  lda #OV_HELP
          jsr ov_load
          jmp x_keys
act_cfgsv lda #OV_HELP
          jsr ov_load
          jmp x_cfgsave
cfg_start lda #OV_HELP
          jsr ov_load
          jsr x_cfgload
          bne cs1                ; headings off: as Command > Headings does it
          jsr act_head
cs1       jmp draw_status

; menu_ov: the menu data (and About) into OVL; A is kept
menu_ov   pha
          lda #OV_MENU
          jsr ov_load
          pla
          rts

; menu actions that live in overlays
act_load  lda #0                 ; the picker first, then the file overlay
          jsr pick_go
          bcs px1
          lda #OV_FILE
          jsr ov_load
          jmp x_load
px1       rts
act_save  lda #1
          jsr pick_go
          bcs px1
          lda #OV_FILE
          jsr ov_load
          jmp x_save
act_fdel  lda #0                 ; /LDW, /LRW (the picker deletes and renames)
fdel2     sta pk_xt
          lda #2
          bne pick_go
act_fdeld lda #1                 ; /LDD
          bne fdel2
act_fdelt lda #2                 ; /LDT
          bne fdel2
act_fren  lda #0
fren2     sta pk_xt
          lda #3
          bne pick_go
act_frend lda #1
          bne fren2
act_frent lda #2
          bne fren2

; Data > Load DIF, Save DIF, Save text: the questions (OV_DATA), the file
; (OV_PICK), then the work (OV_DATA)
act_lddif lda #0
          ldx #4
          bne dgo
act_svdif lda #1
          ldx #5
          bne dgo
act_svtxt lda #2
          ldx #6
          bne dgo
act_svcsv lda #OV_HELP           ; Data > Save CSV: the range, the file, the
          jsr ov_load            ; work (in OV_HELP: OV_DATA is full)
          jsr x_cask
          bcs px3
          lda #7
          jsr pick_go
          bcs px3
          lda #OV_HELP
          jsr ov_load
          jmp x_csv
px3       rts
act_print lda #3                 ; Command > Print: the questions, then the work
          sta dsub               ; (to P:, no file to choose)
          lda #OV_DATA
          jsr ov_load
          jsr x_dask
          bcs px2
          jmp x_ddo
px2       rts
dgo       sta dsub
          stx dmode
          lda #OV_DATA
          jsr ov_load
          jsr x_dask
          bcs px
          lda dmode
          jsr pick_go
          bcs px
          lda #OV_DATA
          jsr ov_load
          jmp x_ddo
pick_go   sta pk_mode
          lda #OV_PICK
          jsr ov_load
          jmp x_pick
px        rts
act_wipe  lda #OV_CMD1
          jsr ov_load
          jmp x_wipe
act_speed lda #OV_SPEED
          jsr ov_load
          jmp x_speed

; Format menu items 0-9 (Justify .. Unformat), Global Format, Unformat,
; Width, Command Width and Go to: overlay OV_CMD1
act_f0    ldx #0
          beq fmt_go
act_f1    ldx #1
          bne fmt_go
act_f2    ldx #2
          bne fmt_go
act_f3    ldx #3
          bne fmt_go
act_f4    ldx #4
          bne fmt_go
act_f5    ldx #5
          bne fmt_go
act_f6    ldx #6
          bne fmt_go
act_f7    ldx #7
          bne fmt_go
act_f8    ldx #8
          bne fmt_go
act_f9    ldx #9
fmt_go    stx fmt_op
          lda #OV_CMD1
          jsr ov_load
          jmp x_fmt
act_gfmt  lda #OV_CMD1
          jsr ov_load
          jmp x_gfmt
act_gunf  lda #OV_CMD1
          jsr ov_load
          jmp x_gunf
act_gwid  lda #OV_CMD1
          jsr ov_load
          jmp x_gwidth
act_width lda #OV_CMD1
          jsr ov_load
          jmp x_width
act_goto  lda #OV_CMD1
          jsr ov_load
          jmp x_goto

; Edit menu: Copy, Move, Insert, Delete: overlay OV_CMD2
act_copy  lda #OV_CMD2
          jsr ov_load
          jmp x_copy
act_move  lda #OV_CMD2
          jsr ov_load
          jmp x_move
act_ins   lda #OV_CMD2
          jsr ov_load
          jmp x_insert
act_del   lda #OV_CMD2
          jsr ov_load
          jmp x_delete

; Command > Titles, Window, Headings, Sort: overlay OV_CMD3
act_titl  lda #OV_CMD3
          jsr ov_load
          jmp x_titles
act_win   lda #OV_CMD3
          jsr ov_load
          jmp x_window
act_head  lda #OV_CMD3
          jsr ov_load
          jmp x_heads
act_sort  lda #OV_CMD3
          jsr ov_load
          jmp x_sort

; Global > Text overflow: long labels typed from now on run on (or not)
; Options > Atari printer codes: condensed print the XMM801 / 825 way
act_prn   lda prn_atari
          eor #1
          sta prn_atari
          rts

; Options > Mouse in port 1 (the code is in the settings overlay)
act_mport lda #OV_HELP
          jsr ov_load
          jmp x_mport

act_text  lda text_ovf
          eor #1
          sta text_ovf
          rts

; act_expert: the / command line. x_expert reads and checks a command and
; queues the keys that answer its dialogs; the command itself then runs
; (loading its own overlay) with getkey taking the queued keys first.
act_expert
          lda #OV_EXP
          jsr ov_load
          jsr x_expert            ; C set: nothing to run
          bcs ex_x
          lda #1
          sta kq_on
          jsr ex_go
          lda #0
          sta kq_on
          sta kq_n
          lda #OV_EXP             ; then put the cursor back, if a range
          jsr ov_load             ; was given as a selection
          jmp x_after
ex_go     jmp (xv)
ex_x      rts

; getkey: the next key code: a queued one, or from the keyboard (with the
; click). When a queued command runs out of keys, Esc.
.proc getkey
          lda kq_n
          beq kb
          dec kq_n
          ldx kq_i
          inc kq_i
          lda kq,x
          rts
kb        lda kq_on
          beq w
          lda #$1C
          rts
w         lda CH
          cmp #$FF
          beq w
          ldx #$FF
          stx CH
          pha
          jsr keyclick
          pla
          rts
.endp

fmt_op    dta 0                 ; Format item (resident: set before the overlay loads)
pk_mode   dta 0                 ; file picker: 0 load, 1 save, 2 delete, 3 rename,
                                ; 4 load DIF, 5 save DIF, 6 save text
pk_xt     dta 0                 ; delete / rename: 0 .SC, 1 .DIF, 2 .TXT
dsub      dta 0                 ; Data command: 0 load DIF, 1 save DIF, 2 save text
dmode     dta 0
dord      dta 0                 ; 'R' or 'C'
dop       dta 0                 ; 'O' + - * /
dc1       dta 0                 ; the cell, or the range
dr1       dta 0
dc2       dta 0
dr2       dta 0
dirty     dta 0                 ; the sheet has changed since it was saved or loaded
text_ovf  dta 1
mouse_p1  dta 0                 ; the mouse: 0 port 2, 1 port 1
prn_atari dta 0                 ; printer: 0 Epson codes, 1 Atari (XMM801, 825)                 ; long labels run on into empty cells
spl       dta 0                 ; where the window is split (screen row or column)
kq_on     dta 0                 ; a / command is running
kq_n      dta 0                 ; keys queued
kq_i      dta 0
xv        dta a(0)              ; the command's action
xsel      dta 0                 ; it was given a range: cursor to put back
xcur      .ds 4                 ; (cursor and window)
kq        .ds 48
