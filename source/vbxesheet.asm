; ===========================================================================
; VBXE Sheet - an 80-column spreadsheet for Atari 8-bit computers with VBXE
; Milestone 7: commands, titles, windows, sort and the / command line.
;
; Build:  mads vbxesheet.asm -o:build/vbxesheet.xex -l:build/vbxesheet.lst -t:build/vbxesheet.lab
; Runs under MyDOS and SpartaDOS X (CIO only). Esc returns to DOS.
; ===========================================================================

        icl 'inc/hw.inc'
        icl 'inc/vbxe.inc'
        icl 'inc/memmap.inc'

        org PROG_START

.proc main
        lda #$FF
        sta CH
        jsr vbxe_detect
        bcc found
        jmp no_vbxe

found   lda SDLSTL              ; remember the DOS screen
        sta old_dl
        lda SDLSTH
        sta old_dl+1
        lda COLOR4
        sta old_bk

        jsr vbxe_init           ; window, font, XDL, palette (display still off)
        jsr store_init          ; clear the cell index (64K of VRAM)
        jsr caps_init
        jsr view_init
        jsr draw_frame
        jsr view_draw
        jsr wait_vbl
        lda #<antic_dl          ; ANTIC shows only blank lines behind the overlay
        sta SDLSTL
        lda #>antic_dl
        sta SDLSTH
        lda #0
        sta COLOR4
        jsr vbxe_show
        jsr fpx_load            ; the faster multiply and divide, to $9C40
        jsr mouse_on
        jsr cfg_start           ; the settings file, if there is one

loop    lda quit_flag               ; File > Quit
        jne quit
        jsr mouse_poll
        lda m_moved
        ora m_down
        ora m_up
        beq opt
        jsr ptr_hide
        jsr mouse_event
        jsr ptr_show

opt     jsr drag_edge               ; (also while the pointer is still)
        lda CONSOL                  ; OPTION: open / close the menus
        and #$04
        bne optup
        lda opt_held
        bne kb
        lda #1
        sta opt_held
        jsr ptr_hide
        jsr menu_option
        jsr ptr_show
        jmp kb
optup   lda #0
        sta opt_held

        lda CONSOL                  ; START: recalculate, as in SynCalc
        and #$01
        bne stup
        lda st_held
        bne kb
        lda #1
        sta st_held
        lda menu_open
        bpl kb
        lda editing
        bne kb
        jsr ptr_hide
        jsr act_recalc
        jsr ptr_show
        jmp kb
stup    lda #0
        sta st_held

        lda CONSOL                  ; SELECT: to the other pane of a split window
        and #$02
        bne slup
        lda sl_held
        bne kb
        lda #1
        sta sl_held
        lda menu_open
        bpl kb
        lda editing
        bne kb
        jsr ptr_hide
        jsr pane_switch
        jsr ptr_show
        jmp kb
slup    lda #0
        sta sl_held

kb      lda CH
        cmp #$FF
        jeq loop
        ldx #$FF
        stx CH
        sta key
        jsr keyclick
        jsr ptr_hide
        jsr do_key
        jsr ptr_show
        jmp loop

quit    lda #$FF
        sta CH
        jsr mouse_off
        jsr wait_vbl
        jsr vbxe_off
        lda old_dl
        sta SDLSTL
        lda old_dl+1
        sta SDLSTH
        lda old_bk
        sta COLOR4
        jmp reopen_e
.endp

; do_key: one key press, to the menu, the editor or the sheet
.proc do_key
        lda msg_on                  ; a message stays up until the next key
        beq m0
        lda #0
        sta msg_on
        jsr draw_status
        jsr mode_word
m0      lda key
        jsr key_caps
        bcs x
        lda key
        ldx menu_open
        bpl mn
        ldx editing
        bne ed
        cmp #KEY_ESC
        bne vk
        jmp act_quit                ; Esc on the sheet: quit, after asking
x       rts
vk      jmp view_key
ed      jmp edit_key
mn      jmp menu_key
.endp

; mouse_event: the pointer moved or the button changed
.proc mouse_event
        lda menu_open
        bpl mm
        lda my                      ; the entry line: place the edit cursor
        cmp #ROW_ENTRY
        bne ne
        jmp mouse_entry
ne      lda editing
        bne edm
        lda my
        bne sh
        lda m_down                  ; press on a title opens its menu
        beq x
        jsr bar_hit
        bmi x
        pha
        lda #$FF
        sta menu_sel
        pla
        jmp menu_open_idx
sh      jmp mouse_sheet
mm      jmp menu_mouse
edm     lda m_down                  ; typing a formula: a click on a cell points at it
        beq x
        lda emode
        cmp #1
        bne x
        jsr ptr_cell
        bcs x
        lda #$FF
        jmp pt_key
x       rts
.endp

; mouse_entry: a press (or a drag) on the entry line puts the edit cursor
; under the pointer; when not editing, a press starts editing the cell first
.proc mouse_entry
        lda m_down
        bne go
        lda m_btn                   ; dragging along the line with the button held
        beq x
        lda m_moved
        beq x
        lda editing
        beq x
go      lda editing
        bne ed
        jsr edit_cell               ; (an empty cell has nothing to edit)
        lda editing
        beq x
ed      lda pmode                   ; on the entry line: edit mode
        beq ed1
        lda #0
        sta pmode
        jsr pt_end
        jsr mode_word
ed1     lda mx
        sec
        sbc #EDIT_X
        bcs in
        lda #0                      ; left of the text: its start
in      clc
        adc escr
        bcs end
        cmp elen
        bcc set
end     lda elen                    ; past the end: after the last character
set     sta epos
        jmp draw_edit
x       rts
.endp

opt_held dta 0
st_held dta 0
sl_held dta 0

; no_vbxe: explain and wait for a key, then back to DOS
.proc no_vbxe
        ldx #0
        lda #CIO_PUTCHR
        sta ICCOM
        lda #<msg_novbxe
        sta ICBAL
        lda #>msg_novbxe
        sta ICBAH
        lda #<(msg_novbxe_end - msg_novbxe)
        sta ICBLL
        lda #>(msg_novbxe_end - msg_novbxe)
        sta ICBLH
        jsr CIOV
wait    lda CH
        cmp #$FF
        beq wait
        lda #$FF
        sta CH
        rts
.endp

; reopen_e: close and reopen the screen editor so DOS gets a clean screen
.proc reopen_e
        ldx #0
        lda #CIO_CLOSE
        sta ICCOM
        jsr CIOV
        ldx #0
        lda #CIO_OPEN
        sta ICCOM
        lda #<edev
        sta ICBAL
        lda #>edev
        sta ICBAH
        lda #$0C
        sta ICAX1
        lda #0
        sta ICAX2
        jmp CIOV
edev    dta c'E:',$9B
.endp

; wait_vbl: wait for the next vertical blank
.proc wait_vbl
        lda RTCLOK+2
w       cmp RTCLOK+2
        beq w
        rts
.endp

        icl 'src/vbxe.asm'
        icl 'src/screen.asm'
        icl 'src/view.asm'
        icl 'src/store.asm'
        icl 'src/render.asm'
        icl 'src/edit.asm'
        icl 'src/sound.asm'
        icl 'src/mouse.asm'
        icl 'src/menu.asm'
        icl 'src/formula.asm'
        icl 'src/ovl.asm'

key     dta 0
old_dl  dta a(0)
old_bk  dta 0

; (msg_novbxe is in init.asm: with no VBXE that overlay is still at OVL)

        icl 'src/filedata.asm'
        icl 'src/dlgres.asm'

; (src/fpadd.asm, a faster add, is not used: FPADD.XEX showed the OS's add
; is as fast and that it matches the OS exactly - see README, step 5)

; work areas of the arithmetic (fp.asm, fpadd.asm): scratch within one call,
; so they can sit where nothing else runs while a sum is worked out - the
; top of the overlay area (every overlay ends below fpw_tab; an overlay
; loaded later may overwrite it, which is fine) and the OS's display list at
; $9C20-$9C3F (unused once VBXE Sheet has the display; E: rebuilds it)
fpw_tab = $9B90                 ; T[1..9], H[1..9] (108 bytes)
fpw_mb  = $9C20                 ; multiplier (5)
fpw_pb  = $9C25                 ; PL, PH (20) - multiply
fpw_rem = $9C25                 ; remainder (6) - divide
fpw_quo = $9C2B                 ; quotient (6) - divide
fpa_w   = $9C39                 ; the other operand (6) - add
fpa_e   = $9C3F                 ; (1)

; ANTIC display list: blank lines only (kept inside one 1K block: it must
; start at or after $7C00 and end by $8000)
antic_dl
        :3 dta $70              ; (JVB waits for the next frame: the rest stays blank)
        dta $41, a(antic_dl)

        .if * > $8000
        .error 'program code runs into the MEMAC window at $8000'
        .endif
        .if antic_dl < $7C00
        .error 'the display list would cross a 1K boundary'
        .endif


; --- overlays: each loads at OVL and is copied to VBXE memory at once -----
        org OVL
        icl 'src/file.asm'
        .if * > fpw_tab
        .error 'file overlay is too big'
        .endif
        ini ovi_file

        org OVL
        icl 'src/speed.asm'
        .if * > fpw_tab
        .error 'speed overlay is too big'
        .endif
        ini ovi_speed

        org OVL
        icl 'src/cmd1.asm'
        .if * > fpw_tab
        .error 'command overlay 1 is too big'
        .endif
        ini ovi_cmd1

        org OVL
        icl 'src/cmd2.asm'
        .if * > fpw_tab
        .error 'command overlay 2 is too big'
        .endif
        ini ovi_cmd2

        org OVL
        icl 'src/cmd3.asm'
        .if * > fpw_tab
        .error 'command overlay 3 is too big'
        .endif
        ini ovi_cmd3

        org OVL
        icl 'src/expert.asm'
        .if * > fpw_tab
        .error 'expert overlay is too big'
        .endif
        ini ovi_exp

        org OVL
        icl 'src/menudata.asm'
        icl 'src/about.asm'
        .if * > fpw_tab
        .error 'menu overlay is too big'
        .endif
        ini ovi_menu

        org OVL
        icl 'src/pick.asm'
        .if * > OVL+OVL_SIZE            ; (the picker does no multiply or divide,
                                        ; so it may use fpw_* as the copy does)
        .error 'picker overlay is too big'
        .endif
        ini ovi_pick

        org OVL
        icl 'src/dif.asm'
        .if * > fpw_tab
        .error 'data overlay is too big'
        .endif
        ini ovi_data

        org OVL
        icl 'src/help.asm'
        .if * > fpw_tab
        .error 'help overlay is too big'
        .endif
        ini ovi_help

        org OVL
        icl 'src/lbl.asm'
        .if * > fpw_tab
        .error 'labels overlay is too big'
        .endif
        ini ovi_lbl

        org OVL
        icl 'src/init.asm'
        .if * > OVL+OVL_SIZE
        .error 'set-up overlay is too big'
        .endif
        ini ovi_init

        org FPX
        icl 'src/fp.asm'
        ini fpx_store

        run main
