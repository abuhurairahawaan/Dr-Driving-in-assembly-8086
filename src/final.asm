; Dr. Driving Lite - COAL final project - PHASE 3 (final: menu + highway + parking + bonus)
; build: copy both member files together:  copy /b phase3_member1.asm+phase3_member2.asm phase3.asm
;        then: nasm phase3.asm -o drlite.com
[org 0x0100]
 jmp start

NBLD equ 8                 ; table size used by data (buildings are drawn from Phase 2 on)

; ===== PHASE 3 - MEMBER 1 =====
; core.asm - video, keyboard hook, drawing primitives, text
SCRW equ 320
HZ equ 64
DASHY equ 166

; level constants (highway + shared driving)
NCARS equ 5
CARSPD equ 1
ACCEL equ 70
BRAKE equ 200
FRIC equ 12
SPDMAX equ 30720
REVMAX equ -5120
TIMEMAX equ 5250
FUELMAX equ 8000
FUELLOW equ 2000
GOAL equ 8000
COLLPEN equ 50

K_ESC equ 0x01
K_1 equ 0x02
K_2 equ 0x03
K_ENTER equ 0x1C
K_H equ 0x23
K_V equ 0x2F
K_SPACE equ 0x39
K_UP equ 0x48
K_LEFT equ 0x4B
K_RIGHT equ 0x4D
K_DOWN equ 0x50

C_BLACK equ 0
C_WHITE equ 1
C_SKY equ 2
C_GRASS1 equ 3
C_GRASS2 equ 4
C_ROAD1 equ 5
C_ROAD2 equ 6
C_ORANGE equ 7
C_ORANGE2 equ 8
C_DASH equ 9
C_RED equ 10
C_YELLOW equ 11
C_GREEN equ 12
C_BLUE equ 13
C_TEAL equ 14
C_LGRAY equ 15
C_DGRAY equ 16
C_TRACK equ 17
C_CONE equ 18
C_DKGREEN equ 19
C_GLASS equ 20
C_WHEEL equ 21
C_CREAM equ 22
C_BROWN equ 23
C_ORANGE_L equ 24
C_BLUE_L equ 25
C_BLUE_D equ 26
C_TEAL_L equ 27
C_TEAL_D equ 28
C_RED_L equ 29
C_RED_D equ 30
C_YELLOW_L equ 31
C_YELLOW_D equ 32
C_WHITE_D equ 33
C_BRAKE equ 34
C_GLASSL equ 35
C_SKYT equ 36
C_SKYM equ 37
C_HAZE equ 38
C_SHOULD equ 39
C_BRICK equ 40
C_BRICKD equ 41
C_SAND equ 42
C_SANDD equ 43
C_CONC equ 44
C_CONCD equ 45
C_TOWER equ 46
C_TOWERL equ 47
C_WINLIT equ 48
C_AWN equ 49
C_LEAF1 equ 50
C_LEAF2 equ 51
C_TRUNK equ 52
C_HILL1 equ 53
C_HILL2 equ 54
C_CLOUD2 equ 55
C_METAL equ 56
C_METALD equ 57
C_SUN equ 58
C_SUNG equ 59
C_GRASS3 equ 60
C_LEAF3 equ 61

%macro SETTXT 2
 mov word [tcol], %1
 mov word [tscl], %2
 mov word [tadv], %2*8
%endmacro

; ---------------- video ----------------
init_video:
 pusha
 mov ax, 0x0013
 int 0x10
 push es
 push cs
 pop es
 mov ax, 0x1012
 xor bx, bx
 mov cx, PALN
 mov dx, palette
 int 0x10
 pop es
 push es
 mov ax, 0x1130
 mov bh, 3
 int 0x10
 mov [fontoff], bp
 mov ax, es
 mov [fontseg], ax
 pop es
 mov ax, cs
 add ax, 0x1000
 mov [bufseg], ax
 popa
 ret

shutdown_video:
 mov ax, 0x0003
 int 0x10
 ret

flip:
 pusha
 push ds
 push es
 mov dx, 0x3DA
.w1:
 in al, dx
 test al, 8
 jnz .w1
.w2:
 in al, dx
 test al, 8
 jz .w2
 mov ax, [bufseg]
 mov ds, ax
 mov ax, 0xA000
 mov es, ax
 xor si, si
 xor di, di
 mov cx, 32000
 cld
 rep movsw
 pop es
 pop ds
 popa
 ret

; ---------------- keyboard ----------------
hook_kb:
 push es
 xor ax, ax
 mov es, ax
 mov ax, [es:9*4]
 mov [oldkb], ax
 mov ax, [es:9*4+2]
 mov [oldkb+2], ax
 cli
 mov word [es:9*4], kb_isr
 mov [es:9*4+2], cs
 sti
 pop es
 ret

unhook_kb:
 push es
 xor ax, ax
 mov es, ax
 mov ax, [oldkb]
 mov bx, [oldkb+2]
 cli
 mov [es:9*4], ax
 mov [es:9*4+2], bx
 sti
 pop es
 ret

kb_isr:
 push ax
 push bx
 push ds
 push cs
 pop ds
 in al, 0x60
 cmp al, 0xE0
 je .eoi
 cmp al, 0xE1
 je .eoi
 mov bl, al
 and bl, 0x7F
 xor bh, bh
 test al, 0x80
 jnz .release
 cmp byte [keys+bx], 0
 jne .eoi
 mov byte [keys+bx], 1
 mov byte [kpress+bx], 1
 jmp .eoi
.release:
 mov byte [keys+bx], 0
.eoi:
 mov al, 0x20
 out 0x20, al
 pop ds
 pop bx
 pop ax
 iret

clear_kp:
 pusha
 push es
 push cs
 pop es
 mov di, kpress
 mov cx, 64
 xor ax, ax
 cld
 rep stosw
 pop es
 popa
 ret

; ---------------- primitives (ES = back buffer) ----------------
clear_buf:                 ; AL = colour
 pusha
 mov ah, al
 xor di, di
 mov cx, 32000
 cld
 rep stosw
 popa
 ret

fillrect:                  ; AX=x BX=y CX=w DX=h SI=colour (clipped)
 pusha
 cmp ax, 0
 jge .x1
 add cx, ax
 xor ax, ax
.x1:
 mov di, ax
 add di, cx
 cmp di, SCRW
 jle .x2
 mov cx, SCRW
 sub cx, ax
.x2:
 cmp cx, 0
 jle .out
 cmp bx, 0
 jge .y1
 add dx, bx
 xor bx, bx
.y1:
 mov di, bx
 add di, dx
 cmp di, 200
 jle .y2
 mov dx, 200
 sub dx, bx
.y2:
 cmp dx, 0
 jle .out
 mov di, bx
 shl di, 8
 shl bx, 6
 add di, bx
 add di, ax
 mov ax, si
 mov ah, al
 mov bp, cx
 cld
.row:
 mov cx, bp
 push di
 shr cx, 1
 rep stosw
 test bp, 1
 jz .nb
 stosb
.nb:
 pop di
 add di, SCRW
 dec dx
 jnz .row
.out:
 popa
 ret

fillcircle:                ; AX=cx BX=cy CX=r SI=colour
 pusha
 mov [fc_cx], ax
 mov [fc_cy], bx
 mov [fc_r], cx
 mov [fc_col], si
 mov ax, cx
 mul cx
 mov [fc_r2], ax
 mov word [fc_dy], 0
 mov ax, [fc_r]
 mov [fc_x], ax
.row:
.adj:
 mov ax, [fc_x]
 mul ax
 mov bx, ax
 mov ax, [fc_dy]
 mul ax
 add ax, bx
 cmp ax, [fc_r2]
 jbe .ok
 dec word [fc_x]
 jmp .adj
.ok:
 mov ax, [fc_cx]
 sub ax, [fc_x]
 mov cx, [fc_x]
 shl cx, 1
 inc cx
 mov dx, 1
 mov si, [fc_col]
 mov bx, [fc_cy]
 add bx, [fc_dy]
 call fillrect
 cmp word [fc_dy], 0
 je .nx
 mov bx, [fc_cy]
 sub bx, [fc_dy]
 call fillrect
.nx:
 inc word [fc_dy]
 mov ax, [fc_dy]
 cmp ax, [fc_r]
 jbe .row
 popa
 ret

ring:                      ; AX=cx BX=cy CX=Rout DX=Rin SI=colour
 pusha
 mov [rg_cx], ax
 mov [rg_cy], bx
 mov [rg_R], cx
 mov [rg_r], dx
 mov [rg_col], si
 mov ax, cx
 mul cx
 mov [rg_R2], ax
 mov ax, [rg_r]
 mul ax
 mov [rg_r2], ax
 mov ax, [rg_R]
 mov [rg_xo], ax
 mov ax, [rg_r]
 mov [rg_xi], ax
 mov word [rg_dy], 0
.row:
.ao:
 mov ax, [rg_xo]
 mul ax
 mov bx, ax
 mov ax, [rg_dy]
 mul ax
 add ax, bx
 cmp ax, [rg_R2]
 jbe .aok
 dec word [rg_xo]
 jmp .ao
.aok:
 mov ax, [rg_dy]
 cmp ax, [rg_r]
 jae .full
.ai:
 mov ax, [rg_xi]
 mul ax
 mov bx, ax
 mov ax, [rg_dy]
 mul ax
 add ax, bx
 cmp ax, [rg_r2]
 jbe .aiok
 dec word [rg_xi]
 jmp .ai
.aiok:
 mov bx, [rg_cy]
 add bx, [rg_dy]
 call .spans
 cmp word [rg_dy], 0
 je .nx
 mov bx, [rg_cy]
 sub bx, [rg_dy]
 call .spans
 jmp .nx
.full:
 mov ax, [rg_cx]
 sub ax, [rg_xo]
 mov cx, [rg_xo]
 shl cx, 1
 inc cx
 mov dx, 1
 mov si, [rg_col]
 mov bx, [rg_cy]
 add bx, [rg_dy]
 call fillrect
 cmp word [rg_dy], 0
 je .nx
 mov bx, [rg_cy]
 sub bx, [rg_dy]
 call fillrect
.nx:
 inc word [rg_dy]
 mov ax, [rg_dy]
 cmp ax, [rg_R]
 jbe .row
 popa
 ret
.spans:                    ; BX = y
 mov ax, [rg_cx]
 sub ax, [rg_xo]
 mov cx, [rg_xo]
 sub cx, [rg_xi]
 mov dx, 1
 mov si, [rg_col]
 call fillrect
 mov ax, [rg_cx]
 add ax, [rg_xi]
 inc ax
 call fillrect
 ret

; ---------------- text (8x8 BIOS ROM font) ----------------
putc:                      ; DL=char AX=x BX=y  (tcol, tscl)
 pusha
 mov [pc_x], ax
 mov [pc_y], bx
 push ds
 push es
 xor dh, dh
 mov si, dx
 shl si, 3
 add si, [fontoff]
 mov ax, [fontseg]
 mov ds, ax
 push cs
 pop es
 mov di, glyph
 mov cx, 4
 cld
 rep movsw
 pop es
 pop ds
 mov word [pc_r], 0
.row:
 mov bx, [pc_r]
 mov al, [glyph+bx]
 mov [pc_bits], al
 mov word [pc_c], 0
.col:
 mov cl, [pc_c]
 mov al, 0x80
 shr al, cl
 test [pc_bits], al
 jz .skip
 mov bx, [tscl]
 mov ax, [pc_c]
 mul bx
 add ax, [pc_x]
 push ax
 mov ax, [pc_r]
 mul bx
 add ax, [pc_y]
 mov bx, ax
 pop ax
 mov cx, [tscl]
 mov dx, cx
 mov si, [tcol]
 call fillrect
.skip:
 inc word [pc_c]
 cmp word [pc_c], 8
 jb .col
 inc word [pc_r]
 cmp word [pc_r], 8
 jb .row
 popa
 ret

print_str:                 ; DS:SI zero-terminated, AX=x BX=y
 pusha
 mov bp, ax
.l:
 lodsb
 or al, al
 jz .e
 mov dl, al
 mov ax, bp
 call putc
 add bp, [tadv]
 jmp .l
.e:
 popa
 ret

num2buf:                   ; AX -> numbuf[0..4] ascii
 push ax
 push bx
 push dx
 push si
 push cx
 mov si, numbuf+4
 mov bx, 10
 mov cx, 5
.d:
 xor dx, dx
 div bx
 add dl, '0'
 mov [si], dl
 dec si
 loop .d
 pop cx
 pop si
 pop dx
 pop bx
 pop ax
 ret

print_num:                 ; AX=x BX=y DX=value CL=digits (zero padded)
 pusha
 mov [pn_x], ax
 mov [pn_y], bx
 xor ch, ch
 mov [pn_w], cx
 mov ax, dx
 call num2buf
 mov cx, [pn_w]
 mov si, numbuf+5
 sub si, cx
 jmp pn_draw

print_num_nz:              ; AX=x BX=y DX=value (no leading zeros)
 pusha
 mov [pn_x], ax
 mov [pn_y], bx
 mov ax, dx
 call num2buf
 mov si, numbuf
 mov cx, 5
.sk:
 cmp cx, 1
 je pn_draw
 cmp byte [si], '0'
 jne pn_draw
 inc si
 dec cx
 jmp .sk

pn_draw:                   ; SI=first digit CX=count ; stores pn_endx
 mov ax, [pn_x]
.l:
 mov dl, [si]
 mov bx, [pn_y]
 call putc
 add ax, [tadv]
 inc si
 loop .l
 mov [pn_endx], ax
 popa
 ret

; ---------------- line / polar (bonus HUD) ----------------
line:                      ; AX=x0 BX=y0 CX=x1 DX=y1 SI=colour (ES=buffer, clipped)
 pusha
 mov [ln_x], ax
 mov [ln_y], bx
 mov [ln_x1], cx
 mov [ln_y1], dx
 mov [ln_col], si
 mov ax, cx
 sub ax, [ln_x]
 mov word [ln_sx], 1
 jge .a1
 neg ax
 mov word [ln_sx], -1
.a1:
 mov [ln_dx], ax
 mov ax, dx
 sub ax, [ln_y]
 mov word [ln_sy], 1
 jge .a2
 neg ax
 mov word [ln_sy], -1
.a2:
 neg ax
 mov [ln_dy], ax
 add ax, [ln_dx]
 mov [ln_err], ax
.loop:
 mov bx, [ln_y]
 cmp bx, 200
 jae .skip
 mov ax, [ln_x]
 cmp ax, SCRW
 jae .skip
 mov di, bx
 shl di, 8
 shl bx, 6
 add di, bx
 add di, ax
 mov ax, [ln_col]
 mov [es:di], al
.skip:
 mov ax, [ln_x]
 cmp ax, [ln_x1]
 jne .step
 mov ax, [ln_y]
 cmp ax, [ln_y1]
 je .done
.step:
 mov ax, [ln_err]
 shl ax, 1
 cmp ax, [ln_dy]
 jl .noxs
 mov bx, [ln_dy]
 add [ln_err], bx
 mov bx, [ln_sx]
 add [ln_x], bx
.noxs:
 cmp ax, [ln_dx]
 jg .loop
 mov bx, [ln_dx]
 add [ln_err], bx
 mov bx, [ln_sy]
 add [ln_y], bx
 jmp .loop
.done:
 popa
 ret

polar:                     ; CX=radius BX=angle (0..71, 5 deg steps, 0=right, ccw) -> AX=dx DX=dy (screen)
 push bx
 push cx
 push si
 mov si, bx
 shl si, 1
 mov ax, [sintab+si]
 imul cx
 sar ax, 6
 neg ax
 mov [pl_dy], ax
 add si, 36
 cmp si, 144
 jb .c
 sub si, 144
.c:
 mov ax, [sintab+si]
 imul cx
 sar ax, 6
 mov [pl_dx], ax
 pop si
 pop cx
 pop bx
 mov ax, [pl_dx]
 mov dx, [pl_dy]
 ret

; data.asm - variables, tables, strings
oldkb: dd 0
keys: times 128 db 0
kpress: times 128 db 0

bufseg: dw 0
fontseg: dw 0
fontoff: dw 0

tcol: dw 1
tscl: dw 1
tadv: dw 8
glyph: times 8 db 0
numbuf: times 6 db 0
pc_x: dw 0
pc_y: dw 0
pc_r: dw 0
pc_c: dw 0
pc_bits: db 0
pn_x: dw 0
pn_y: dw 0
pn_w: dw 0
pn_endx: dw 0
fc_cx: dw 0
fc_cy: dw 0
fc_r: dw 0
fc_r2: dw 0
fc_col: dw 0
fc_dy: dw 0
fc_x: dw 0
rg_cx: dw 0
rg_cy: dw 0
rg_R: dw 0
rg_r: dw 0
rg_R2: dw 0
rg_r2: dw 0
rg_col: dw 0
rg_dy: dw 0
rg_xo: dw 0
rg_xi: dw 0
cr_x0: dw 0
cr_w: dw 0
cr_base: dw 0
cr_col: dw 0
cr_q: dw 0
cr_w8: dw 0
cr_tl: dw 0
cr_h: dw 0
cr_lt: dw 0
cr_dk: dw 0
cr_lamp: dw 0
cr_bar: dw 0
cr_brk: dw 0
cr_qt: times 17 dw 0
cr_wt: times 17 dw 0
; body colour, highlight, shadow
car_shade: db C_ORANGE, C_ORANGE_L, C_ORANGE2, C_BLUE, C_BLUE_L, C_BLUE_D, C_TEAL, C_TEAL_L, C_TEAL_D
 db C_RED, C_RED_L, C_RED_D, C_WHITE, C_WHITE, C_WHITE_D, C_YELLOW, C_YELLOW_L, C_YELLOW_D
bontop: times 320 db 0

; game state
view: db 0                 ; 0 = first person, 1 = third person
hudmode: db 0              ; 0 = lite, 1 = original (bonus, TODO)
pos: dw 0                  ; distance in 1/8 m
posfrac: dw 0
spdfp: dw 0                ; speed * 256 (km/h), signed
px: dw 0                   ; lateral position, decimetres
camx: dw 0
camoff: dw 0
maxdy: dw 106
lane: db 1
timeleft: dw TIMEMAX
fuel: dw FUELMAX
score: dw 0
scorepos: dw 0
invuln: dw 0
flash: dw 0
hw_end: db 0               ; 0 running, 1 complete, 2 time up, 3 fuel out
patidx: db 0
mb_score: db 0
cpos: times NCARS dw 0
clane: times NCARS db 0
carcol: db C_BLUE, C_TEAL, C_RED, C_WHITE, C_YELLOW
laneX: dw -36, 0, 36
pat_lane: db 1, 0, 2, 1, 0, 2, 2, 0
pat_gap: dw 0, 320, 160, 480, 80, 400, 240, 560
row_dy: dw 0
row_ph: dw 0
row_y: dw 0
row_xl: dw 0
row_xr: dw 0
row_w: dw 0
dc_mask: db 0
dc_dy: dw 0
dc_x: dw 0
dc_w: dw 0

txt_title: db "DR. DRIVING LITE", 0
txt_m1: db "1   HIGHWAY", 0
txt_m2: db "2   PARKING", 0
txt_mv: db "V   VIEW  :", 0
txt_mh: db "H   HUD   :", 0
txt_mq: db "ESC QUIT", 0
txt_hint: db "ARROWS  SPACE=BRAKE", 0
txt_fpp: db "FIRST PERSON", 0
txt_tpp: db "THIRD PERSON", 0
txt_lite: db "LITE        ", 0
txt_orig: db "ORIGINAL    ", 0
txt_time: db "Time", 0
txt_dist: db "DIST ", 0
txt_of: db " / 1000 m", 0
txt_score: db "SCORE ", 0
txt_kmh: db "km/h", 0
txt_fuel: db "FUEL", 0
txt_win: db "LEVEL DONE!", 0
txt_win2: db "You reached 1000 m", 0
txt_timeup: db "TIME IS UP!", 0
txt_fuelout: db "OUT OF FUEL!", 0
txt_fail2: db "Level failed", 0
txt_enter: db "Press ENTER", 0

palette:
 db 0, 0, 0
 db 63, 63, 63
 db 34, 51, 59
 db 26, 42, 24
 db 22, 37, 20
 db 27, 27, 30
 db 22, 22, 25
 db 58, 30, 6
 db 48, 22, 3
 db 9, 9, 11
 db 56, 10, 8
 db 63, 52, 10
 db 14, 50, 20
 db 12, 20, 52
 db 10, 40, 40
 db 48, 48, 50
 db 16, 16, 18
 db 6, 6, 8
 db 63, 30, 0
 db 14, 30, 22
 db 8, 12, 20
 db 5, 5, 6
 db 60, 58, 50
 db 28, 20, 16
 db 63, 44, 14
 db 24, 36, 63
 db 6, 10, 34
 db 22, 54, 52
 db 5, 26, 28
 db 63, 26, 22
 db 34, 5, 5
 db 63, 60, 30
 db 44, 36, 4
 db 44, 44, 48
 db 63, 18, 14
 db 22, 30, 42
 db 14, 30, 56
 db 24, 42, 60
 db 50, 59, 62
 db 38, 36, 31
 db 40, 17, 12
 db 28, 10, 8
 db 50, 43, 32
 db 38, 31, 22
 db 36, 36, 38
 db 24, 24, 27
 db 14, 26, 40
 db 26, 42, 58
 db 62, 56, 30
 db 50, 12, 10
 db 8, 26, 9
 db 16, 42, 14
 db 22, 14, 8
 db 30, 42, 54
 db 20, 38, 34
 db 52, 56, 62
 db 40, 42, 46
 db 22, 24, 28
 db 63, 62, 46
 db 56, 60, 62
 db 24, 40, 22
 db 24, 52, 18
PALN equ ($-palette)/3

; ---- bonus HUD ----
ind_l: dw 0
ind_r: dw 0
spdcap: dw SPDMAX
ln_x: dw 0
ln_y: dw 0
ln_x1: dw 0
ln_y1: dw 0
ln_col: dw 0
ln_sx: dw 0
ln_sy: dw 0
ln_dx: dw 0
ln_dy: dw 0
ln_err: dw 0
pl_dx: dw 0
pl_dy: dw 0
dial_kmh: dw 0
tri_n: dw 0
tickidx: db 42, 37, 32, 28, 23, 18, 13, 8, 4, 71, 66
gridcol: db C_GREEN, C_YELLOW, C_RED
sintab: dw 0, 6, 11, 17, 22, 27, 32, 37, 41, 45, 49, 52, 55, 58, 60, 62, 63, 64, 64, 64, 63, 62, 60, 58, 55, 52, 49, 45, 41, 37, 32, 27, 22, 17, 11, 6, 0, -6, -11, -17, -22, -27, -32, -37, -41, -45, -49, -52, -55, -58, -60, -62, -63, -64, -64, -64, -63, -62, -60, -58, -55, -52, -49, -45, -41, -37, -32, -27, -22, -17, -11, -6

; ---- scenery ----
bld_z: times NBLD dw 0
bld_first: db 0
bld_i: dw 0
bd_dy: dw 0
bd_fh: dw 0
bd_h: dw 0
bd_xa: dw 0
bd_x1: dw 0
bd_w: dw 0
bd_nf: dw 0
bd_s: dw 0
bd_a: dw 0
bd_ww: dw 0
bnf: db 6, 9, 7, 10, 8, 6, 9, 7
bcolt: db C_LGRAY, C_TEAL, C_BROWN, C_CREAM
sp_sh: dw 0

; ---- parking ----
pk_done: db 0
pk_still: dw 0
pk_dist: dw 0
pk_tenth: dw 0
ppos: dw 0
ppx: dw 0
bay_rn: dw 0
bay_df: dw 0
bay_dn: dw 0
dc_h: dw 0
obj_x: dw 0, -32, 32, -20, 20, 32
obj_z: dw 1256, 1224, 1224, 1200, 1200, 1160
obj_hw: db 18, 9, 9, 2, 2, 9
obj_hl: db 3, 16, 16, 2, 2, 16
obj_t: db 2, 0, 0, 1, 1, 0
obj_c: db 0, C_BLUE, C_TEAL, 0, 0, C_YELLOW
hf_tab: db 13, 8, 5
txt_banner: db "Parking, Level 2", 0
txt_sensor: db "SENSOR ", 0
txt_m: db " m", 0
txt_parked: db "PARKED!", 0
txt_parked2: db "Level 2 complete", 0

; ---- environment ----
skycache: times (HZ+1)*SCRW db 0
sl_rel: dw 0
bd_dyn: dw 0
bd_dyf: dw 0
bd_fhn: dw 0
bd_fhf: dw 0
bd_hn: dw 0
bd_hf: dw 0
bd_wall: dw 0
bd_shd: dw 0
bd_win: dw 0
bd_kind: dw 0
bd_w10: dw 0
bd_ybn: dw 0
bd_ybf: dw 0
bd_ytn: dw 0
bd_ytf: dw 0
bd_xn: dw 0
bd_xf: dw 0
bd_k: dw 0
bd_wy: dw 0
bd_wh: dw 0
sw_n: dw 0
sw_xs: dw 0
sw_k: dw 0
sw_yb: dw 0
tr_dy: dw 0
tr_x: dw 0
tr_w: dw 0
tr_h: dw 0
tr_r: dw 0
tr_cy: dw 0
sp_bx: dw 0
sp_by: dw 0
row_rh: dw 0
row_rc: dw 0
hl_col: dw 0
cl_x: dw 0
cl_y: dw 0
cl_c: dw 0
cl_o: dw 0
bxa_t: dw -190, 90
bxb_t: dw -90, 190
bxi_t: dw -90, 90
; wall, shade, window, kind (1 = glass tower)
btype: db C_CONC, C_CONCD, C_GLASS, 0
 db C_BRICK, C_BRICKD, C_GLASS, 0
 db C_SAND, C_SANDD, C_GLASS, 0
 db C_TOWER, C_GLASS, C_TOWERL, 1
 db C_CREAM, C_SANDD, C_GLASS, 0
 db C_BRICK, C_BRICKD, C_GLASS, 0
 db C_LGRAY, C_CONC, C_GLASS, 0
 db C_TOWER, C_GLASS, C_TOWERL, 1
cloud_tab: dw 0, 0, 6, 8, -4, 8, 18, -2, 7, 27, 1, 5
hill1: dw 15, 34, 70, 26, 125, 38, 190, 28, 245, 36, 300, 30, 345, 26, -1
hill2: dw -5, 20, 45, 16, 100, 22, 160, 15, 215, 21, 270, 17, 320, 22, -1
pkb_h: db 22, 32, 26, 38, 24, 30, 28
pkb_c: db C_BRICK, C_CONC, C_SAND, C_TOWER, C_CONC, C_BRICK, C_SAND
bay_lx: dw -90, -54, 54, 90
ws_x: dw -72, -36, 36, 72
; cone bands: bottom/top (1/8 height), width (1/8), light, dark
cone_b: dw 0, 1, 8, C_DGRAY, C_WHEEL
 dw 1, 3, 6, C_CONE, C_ORANGE2
 dw 3, 5, 5, C_WHITE, C_LGRAY
 dw 5, 7, 4, C_CONE, C_ORANGE2
 dw 7, 8, 2, C_CONE, C_ORANGE2

; gfx.asm - projection and sprites
; Camera model: horizon row HZ, row offset dy below horizon <-> depth 6160/dy (units of 1/8 m)
; screen x = 160 + Xrel * dy / 40   (Xrel in decimetres)

proj_x:                    ; AX=Xrel CX=dy -> AX=screen x
 push bx
 push dx
 imul cx
 mov bx, 40
 idiv bx
 add ax, 160
 pop dx
 pop bx
 ret


; CRECT xu, ytop, wu, hu, colour : x in 1/16 of car width, y/h in 1/16 of car height (ytop = top edge above base)
%macro CRECT 5
 mov ax, [cr_x0]
 add ax, [cr_wt+%1*2]
 mov bx, [cr_base]
 sub bx, [cr_qt+%2*2]
 mov cx, [cr_wt+%3*2]
 mov dx, [cr_qt+%4*2]
 mov si, %5
 call fillrect
%endmacro

build_sky:                 ; paints sky, sun, clouds, hills once into skycache
 pusha
 push ds
 push es
 mov es, [bufseg]
 xor ax, ax
 mov cx, SCRW
 xor bx, bx
 mov dx, 18
 mov si, C_SKYT
 call fillrect
 mov bx, 18
 mov si, C_SKYM
 call fillrect
 mov bx, 36
 mov dx, 16
 mov si, C_SKY
 call fillrect
 mov bx, 52
 mov dx, HZ-51
 mov si, C_HAZE
 call fillrect
 mov ax, 252
 mov bx, 24
 mov cx, 15
 mov si, C_SUNG
 call fillcircle
 mov cx, 9
 mov si, C_SUN
 call fillcircle
 mov ax, 30
 mov bx, 22
 call draw_cloud
 mov ax, 105
 mov bx, 36
 call draw_cloud
 mov ax, 170
 mov bx, 14
 call draw_cloud
 mov ax, 285
 mov bx, 44
 call draw_cloud
 mov si, hill1
 mov word [hl_col], C_HILL1
 call draw_hills
 mov si, hill2
 mov word [hl_col], C_HILL2
 call draw_hills
 xor ax, ax
 mov bx, HZ-3
 mov cx, SCRW
 mov dx, 4
 mov si, C_HAZE
 call fillrect
 mov ax, es
 mov ds, ax
 push cs
 pop es
 xor si, si
 mov di, skycache
 mov cx, (HZ+1)*SCRW/2
 cld
 rep movsw
 pop es
 pop ds
 popa
 ret

draw_sky:                  ; ES = back buffer; one fast copy of the cached sky
 pusha
 mov si, skycache
 xor di, di
 mov cx, (HZ+1)*SCRW/2
 cld
 rep movsw
 popa
 ret

draw_hills:                ; SI = table of (x, radius) ending with -1, colour in [hl_col]
 pusha
.h:
 mov ax, [si]
 cmp ax, -1
 je .d
 mov cx, [si+2]
 mov bx, HZ+8
 push si
 mov si, [hl_col]
 call fillcircle
 pop si
 add si, 4
 jmp .h
.d:
 popa
 ret

draw_cloud:                ; AX=x BX=y
 pusha
 mov [cl_x], ax
 mov [cl_y], bx
 mov word [cl_c], C_CLOUD2
 mov word [cl_o], 3
.p:
 mov di, cloud_tab
 mov cx, 4
.c:
 push cx
 mov ax, [di]
 add ax, [cl_x]
 mov bx, [di+2]
 add bx, [cl_y]
 add bx, [cl_o]
 mov cx, [di+4]
 mov si, [cl_c]
 call fillcircle
 pop cx
 add di, 6
 loop .c
 mov ax, [cl_x]
 sub ax, 2
 mov bx, [cl_y]
 add bx, [cl_o]
 mov cx, 32
 mov dx, 5
 mov si, [cl_c]
 call fillrect
 cmp word [cl_o], 0
 je .d
 mov word [cl_c], C_WHITE
 mov word [cl_o], 0
 jmp .p
.d:
 popa
 ret

draw_car_rear:             ; AX=centre x BX=base y CX=w DX=h SI=body colour (realistic rear view)
 pusha
 mov [cr_w], cx
 mov [cr_base], bx
 mov [cr_col], si
 mov [cr_h], dx
 mov si, cx
 shr si, 1
 sub ax, si
 mov [cr_x0], ax
 cmp dx, 14
 jae .detail
 popa
 jmp draw_car_rear_s
.detail:
 xor di, di
.t:
 mov ax, di
 mul word [cr_h]
 shr ax, 4
 mov bx, di
 shl bx, 1
 mov [cr_qt+bx], ax
 mov ax, di
 mul word [cr_w]
 shr ax, 4
 mov [cr_wt+bx], ax
 inc di
 cmp di, 17
 jb .t
 mov ax, [cr_col]
 xor ah, ah
 mov [cr_lt], ax
 mov [cr_dk], ax
 mov bx, car_shade
 mov cx, 6
.f:
 cmp al, [bx]
 jne .n
 mov dl, [bx+1]
 xor dh, dh
 mov [cr_lt], dx
 mov dl, [bx+2]
 mov [cr_dk], dx
 jmp .lamps
.n:
 add bx, 3
 loop .f
.lamps:
 mov word [cr_lamp], C_RED
 mov ax, [cr_dk]
 mov [cr_bar], ax
 cmp word [cr_brk], 0
 je .draw
 mov word [cr_lamp], C_BRAKE
 mov word [cr_bar], C_BRAKE
.draw:
 CRECT 0, 1, 16, 1, C_DGRAY         ; ground shadow
 CRECT 4, 3, 8, 2, C_DASH          ; dark underbody
 CRECT 0, 4, 3, 3, C_WHEEL          ; tyres
 CRECT 13, 4, 3, 3, C_WHEEL
 CRECT 2, 5, 12, 3, [cr_dk]         ; bumper
 CRECT 2, 3, 12, 1, C_WHEEL         ; valance
 CRECT 0, 9, 16, 4, [cr_col]        ; trunk / body
 CRECT 0, 6, 16, 1, [cr_dk]         ; lower shade
 CRECT 0, 9, 16, 1, [cr_lt]         ; shoulder highlight
 CRECT 3, 8, 10, 1, [cr_bar]        ; light bar
 CRECT 0, 9, 3, 2, [cr_lamp]        ; tail lamps
 CRECT 13, 9, 3, 2, [cr_lamp]
 CRECT 0, 7, 3, 1, C_ORANGE         ; indicators
 CRECT 13, 7, 3, 1, C_ORANGE
 CRECT 6, 8, 4, 2, C_CREAM          ; number plate
 CRECT 7, 9, 2, 1, C_LGRAY          ; badge
 CRECT 11, 3, 2, 1, C_LGRAY         ; exhaust tip
 CRECT 2, 13, 12, 4, [cr_col]       ; cabin
 CRECT 3, 16, 10, 3, [cr_col]       ; roof
 CRECT 4, 16, 8, 1, [cr_lt]         ; roof highlight
 CRECT 3, 13, 10, 3, C_GLASS        ; rear window
 CRECT 4, 15, 8, 2, C_GLASS
 CRECT 4, 13, 2, 1, C_GLASSL        ; reflections
 CRECT 5, 12, 2, 1, C_GLASSL
 CRECT 6, 15, 4, 1, [cr_lamp]       ; third brake light
 CRECT 0, 12, 2, 2, [cr_dk]         ; mirrors
 CRECT 14, 12, 2, 2, [cr_dk]
 popa
 ret

draw_car_rear_s:           ; small/far cars (old simple version)
 pusha
 mov [cr_w], cx
 mov [cr_base], bx
 mov [cr_col], si
 mov si, cx
 shr si, 1
 sub ax, si
 mov [cr_x0], ax
 cmp dx, 8
 jae .full
 mov bx, [cr_base]
 sub bx, dx
 mov cx, [cr_w]
 mov si, [cr_col]
 call fillrect
 popa
 ret
.full:
 mov ax, dx
 shr ax, 3
 mov [cr_q], ax
 mov ax, [cr_w]
 shr ax, 3
 mov [cr_w8], ax
 mov ax, [cr_q]
 mov bx, 5
 mul bx
 mov dx, ax
 mov bx, [cr_base]
 sub bx, ax
 mov ax, [cr_x0]
 mov cx, [cr_w]
 mov si, [cr_col]
 call fillrect
 mov ax, [cr_q]
 mov dx, ax
 shl dx, 1
 add dx, ax
 shl ax, 3
 mov bx, [cr_base]
 sub bx, ax
 mov ax, [cr_x0]
 add ax, [cr_w8]
 mov cx, [cr_w]
 sub cx, [cr_w8]
 sub cx, [cr_w8]
 mov si, [cr_col]
 call fillrect
 mov ax, [cr_q]
 mov dx, ax
 shl dx, 1
 mov bx, ax
 shl bx, 3
 sub bx, ax
 neg bx
 add bx, [cr_base]
 mov ax, [cr_w]
 shr ax, 2
 mov cx, [cr_w]
 shr cx, 1
 add ax, [cr_x0]
 mov si, C_GLASS
 call fillrect
 mov ax, [cr_q]
 mov dx, ax
 shl ax, 2
 mov bx, [cr_base]
 sub bx, ax
 mov cx, [cr_w8]
 or cx, cx
 jnz .tl
 mov cx, 1
.tl:
 mov [cr_tl], cx
 mov ax, [cr_x0]
 mov si, C_RED
 call fillrect
 mov ax, [cr_x0]
 add ax, [cr_w]
 sub ax, [cr_tl]
 call fillrect
 mov ax, [cr_q]
 mov dx, ax
 mov bx, [cr_base]
 sub bx, ax
 mov cx, [cr_w]
 shr cx, 2
 mov ax, [cr_x0]
 add ax, [cr_w8]
 mov si, C_BLACK
 call fillrect
 mov ax, [cr_x0]
 add ax, [cr_w]
 sub ax, [cr_w8]
 sub ax, cx
 call fillrect
 popa
 ret

draw_player_car:           ; third-person: player car sits at depth camoff (dy=96)
 mov ax, [px]
 sub ax, [camx]
 mov cx, 96
 call proj_x
 mov bx, 160
 mov cx, 43
 mov dx, 31
 mov si, C_ORANGE
 xor di, di
 cmp byte [keys+K_SPACE], 0
 je .nb
 inc di
.nb:
 mov [cr_brk], di
 call draw_car_rear
 mov word [cr_brk], 0
 ret

; hud.asm - cockpit (bonnet, dash, wheel) and the simple "Lite" HUD
init_tables:
 cld
 xor si, si
.l:
 mov ax, si
 sub ax, 160
 imul ax
 mov bx, 1422
 div bx
 add ax, 148
 mov [bontop+si], al
 inc si
 cmp si, SCRW
 jb .l
 ret

draw_cockpit:              ; first-person: dash + bonnet + steering wheel
 xor ax, ax
 mov bx, DASHY
 mov cx, SCRW
 mov dx, 200-DASHY
 mov si, C_DASH
 call fillrect
 xor di, di
.c:
 xor bh, bh
 mov bl, [bontop+di]
 mov dx, DASHY
 sub dx, bx
 mov ax, di
 mov cx, 1
 mov si, C_ORANGE
 call fillrect
 mov cx, dx
 shr cx, 1
 add bx, cx
 sub dx, cx
 mov cx, 1
 mov si, C_ORANGE2
 call fillrect
 inc di
 cmp di, SCRW
 jb .c
 mov ax, 282
 mov bx, 176
 mov cx, 44
 mov dx, 36
 mov si, C_WHEEL
 call ring
 mov ax, 246
 mov bx, 174
 mov cx, 72
 mov dx, 5
 mov si, C_WHEEL
 call fillrect
 mov ax, 282
 mov bx, 176
 mov cx, 9
 mov si, C_LGRAY
 call fillcircle
 SETTXT C_BLACK, 1
 mov ax, 278
 mov bx, 172
 mov dl, 'S'
 call putc
 ret

draw_dash_strip:           ; third-person: plain dashboard strip
 xor ax, ax
 mov bx, DASHY
 mov cx, SCRW
 mov dx, 200-DASHY
 mov si, C_DASH
 call fillrect
 ret

hud_top:                   ; time bar, distance, score
 SETTXT C_WHITE, 1
 mov ax, 4
 mov bx, 12
 mov si, txt_time
 call print_str
 mov ax, 9
 mov bx, 22
 mov cx, 7
 mov dx, 120
 mov si, C_TRACK
 call fillrect
 mov ax, [timeleft]
 xor dx, dx
 mov cx, 44
 div cx
 mov dx, ax
 mov bx, 142
 sub bx, dx
 mov ax, 9
 mov cx, 7
 mov si, C_RED
 call fillrect
 SETTXT C_WHITE, 1
 mov ax, 24
 mov bx, 6
 mov si, txt_dist
 call print_str
 mov dx, [pos]
 shr dx, 3
 mov ax, 64
 mov bx, 6
 call print_num_nz
 mov ax, [pn_endx]
 mov bx, 6
 mov si, txt_of
 call print_str
 SETTXT C_YELLOW, 1
 mov ax, 24
 mov bx, 15
 mov si, txt_score
 call print_str
 mov dx, [score]
 mov ax, 72
 mov bx, 15
 call print_num_nz
 ret

hud_bottom:                ; speed box + fuel bar
 mov ax, 96
 mov bx, 169
 mov cx, 60
 mov dx, 30
 mov si, C_LGRAY
 call fillrect
 mov ax, 97
 mov bx, 170
 mov cx, 58
 mov dx, 28
 mov si, C_DASH
 call fillrect
 mov ax, [spdfp]
 or ax, ax
 jns .a
 neg ax
.a:
 sar ax, 8
 mov dx, ax
 SETTXT C_YELLOW, 2
 mov ax, 100
 mov bx, 172
 mov cl, 3
 call print_num
 SETTXT C_WHITE, 1
 mov ax, 114
 mov bx, 190
 mov si, txt_kmh
 call print_str
 mov ax, 172
 mov bx, 169
 mov si, txt_fuel
 call print_str
 mov ax, 171
 mov bx, 179
 mov cx, 62
 mov dx, 10
 mov si, C_LGRAY
 call fillrect
 mov ax, 172
 mov bx, 180
 mov cx, 60
 mov dx, 8
 mov si, C_TRACK
 call fillrect
 mov ax, [fuel]
 xor dx, dx
 mov cx, 134
 div cx
 mov cx, ax
 mov si, C_GREEN
 cmp word [fuel], FUELLOW
 jge .fg
 mov si, C_RED
.fg:
 mov ax, 172
 mov bx, 180
 mov dx, 8
 call fillrect
 SETTXT C_WHITE, 1
 mov ax, 172
 mov bx, 191
 mov dl, 'E'
 call putc
 mov ax, 226
 mov bx, 191
 mov dl, 'F'
 call putc
 ret

hud_lite:
 call hud_top
 jmp hud_bottom

; hud_orig.asm - bonus ORIGINAL HUD: speedometer 0-200, fuel dial E-F, gear box D/R,
; indicators + hazard, lane guide arrows (time bar / dist / score come from hud_top)
SPDCX equ 100
SPDCY equ 176
FUELCX equ 212
FUELCY equ 176

hud_select:                ; picks the HUD for the current hudmode (highway)
 cmp byte [hudmode], 0
 jne .o
 call hud_lite
 ret
.o:
 call hud_top
 call hud_orig
 ret

hud_orig:
 pusha
 call dial_speed
 call dial_fuel
 call gear_box
 call indicators
 call lane_panel
 popa
 ret

dial_speed:
 mov ax, SPDCX
 mov bx, SPDCY
 mov cx, 26
 mov si, C_WHITE
 call fillcircle
 mov cx, 25
 mov si, C_BLACK
 call fillcircle
 xor di, di
.t:
 mov bl, [tickidx+di]
 xor bh, bh
 mov cx, 18
 call polar
 add ax, SPDCX
 add dx, SPDCY
 push ax
 push dx
 mov cx, 23
 call polar
 add ax, SPDCX
 add dx, SPDCY
 mov cx, ax
 mov bp, dx
 pop bx
 pop ax
 mov dx, bp
 mov si, C_WHITE
 call line
 inc di
 cmp di, 11
 jb .t
 mov ax, [spdfp]
 or ax, ax
 jns .p
 neg ax
.p:
 sar ax, 8
 mov [dial_kmh], ax
 mov bx, 61
 mul bx
 mov bl, ah
 xor bh, bh
 neg bx
 add bx, 42
 jns .ok
 add bx, 72
.ok:
 mov cx, 19
 call polar
 add ax, SPDCX
 add dx, SPDCY
 mov cx, ax
 mov ax, SPDCX
 mov bx, SPDCY
 mov si, C_RED
 call line
 mov ax, SPDCX
 mov bx, SPDCY
 mov cx, 3
 mov si, C_LGRAY
 call fillcircle
 SETTXT C_YELLOW, 1
 mov ax, SPDCX-12
 mov bx, 188
 mov dx, [dial_kmh]
 mov cl, 3
 call print_num
 ret

dial_fuel:
 mov ax, FUELCX
 mov bx, FUELCY
 mov cx, 21
 mov si, C_WHITE
 call fillcircle
 mov cx, 20
 mov si, C_BLACK
 call fillcircle
 mov ax, [fuel]
 xor dx, dx
 mov cx, 222
 div cx
 mov bx, 36
 sub bx, ax
 mov cx, 16
 call polar
 add ax, FUELCX
 add dx, FUELCY
 mov cx, ax
 mov ax, FUELCX
 mov bx, FUELCY
 mov si, C_ORANGE
 call line
 mov ax, FUELCX
 mov bx, FUELCY
 mov cx, 3
 mov si, C_LGRAY
 call fillcircle
 SETTXT C_WHITE, 1
 mov ax, FUELCX-18
 mov bx, FUELCY+4
 mov dl, 'E'
 call putc
 mov ax, FUELCX+11
 mov dl, 'F'
 call putc
 mov si, C_GREEN
 cmp word [fuel], FUELLOW
 jge .ic
 mov si, C_RED
.ic:
 mov ax, FUELCX-4
 mov bx, FUELCY+9
 mov cx, 8
 mov dx, 9
 call fillrect
 mov ax, FUELCX-2
 mov bx, FUELCY+11
 mov cx, 4
 mov dx, 3
 mov si, C_BLACK
 call fillrect
 ret

gear_box:
 mov ax, 8
 mov bx, 170
 mov cx, 26
 mov dx, 26
 mov si, C_WHITE
 call fillrect
 mov ax, 9
 mov bx, 171
 mov cx, 24
 mov dx, 24
 mov si, C_BLACK
 call fillrect
 cmp word [spdfp], 0
 jge .d
 SETTXT C_RED, 2
 mov dl, 'R'
 jmp .p
.d:
 SETTXT C_GREEN, 2
 mov dl, 'D'
.p:
 mov ax, 13
 mov bx, 175
 call putc
 xor di, di
.gj:
 mov bl, [gridcol+di]
 xor bh, bh
 mov si, bx
 cmp di, 2
 jne .lit
 cmp byte [keys+K_SPACE], 0
 jne .lit
 mov si, C_DGRAY
.lit:
 mov ax, di
 mov dx, 5
 mul dx
 add ax, 172
 mov bx, ax
 xor bp, bp
.gi:
 mov ax, bp
 mov dx, 5
 mul dx
 add ax, 38
 mov cx, 3
 mov dx, 3
 call fillrect
 inc bp
 cmp bp, 3
 jb .gi
 inc di
 cmp di, 3
 jb .gj
 ret

indicators:
 mov si, C_DGRAY
 cmp word [ind_l], 0
 je .l1
 dec word [ind_l]
 test word [ind_l], 4
 jz .l1
 mov si, C_GREEN
.l1:
 mov ax, 134
 mov bx, 178
 call arrow_l
 mov si, C_DGRAY
 cmp word [ind_r], 0
 je .r1
 dec word [ind_r]
 test word [ind_r], 4
 jz .r1
 mov si, C_GREEN
.r1:
 mov ax, 184
 mov bx, 178
 call arrow_r
 mov si, C_DGRAY
 cmp word [invuln], 0
 je .hz
 test word [invuln], 8
 jz .hz
 mov si, C_RED
.hz:
 mov ax, 159
 mov bx, 170
 mov word [tri_n], 10
 call tri_up
 ret

arrow_l:                   ; AX=tip x BX=centre y SI=colour
 pusha
 xor di, di
.k:
 push ax
 push bx
 add ax, di
 sub bx, di
 mov cx, 1
 mov dx, di
 shl dx, 1
 inc dx
 call fillrect
 pop bx
 pop ax
 inc di
 cmp di, 6
 jbe .k
 add ax, 6
 sub bx, 2
 mov cx, 7
 mov dx, 5
 call fillrect
 popa
 ret

arrow_r:                   ; AX=tip x BX=centre y SI=colour
 pusha
 xor di, di
.k:
 push ax
 push bx
 sub ax, di
 sub bx, di
 mov cx, 1
 mov dx, di
 shl dx, 1
 inc dx
 call fillrect
 pop bx
 pop ax
 inc di
 cmp di, 6
 jbe .k
 sub ax, 12
 sub bx, 2
 mov cx, 7
 mov dx, 5
 call fillrect
 popa
 ret

tri_up:                    ; AX=centre x BX=top y SI=colour [tri_n]=rows
 pusha
 xor di, di
.k:
 push ax
 push bx
 sub ax, di
 add bx, di
 mov cx, di
 shl cx, 1
 inc cx
 mov dx, 1
 call fillrect
 pop bx
 pop ax
 inc di
 cmp di, [tri_n]
 jb .k
 popa
 ret

lane_panel:
 mov ax, 206
 mov bx, 4
 mov cx, 26
 mov dx, 24
 mov si, C_WHITE
 call fillrect
 mov ax, 207
 mov bx, 5
 mov cx, 24
 mov dx, 22
 mov si, C_BLACK
 call fillrect
 xor di, di
.a:
 mov si, C_DGRAY
 mov al, [lane]
 xor ah, ah
 cmp ax, di
 jne .col
 mov si, C_ORANGE
.col:
 mov ax, di
 mov dx, 8
 mul dx
 add ax, 211
 mov bx, 8
 mov word [tri_n], 4
 call tri_up
 push ax
 push bx
 dec ax
 add bx, 4
 mov cx, 3
 mov dx, 8
 call fillrect
 pop bx
 pop ax
 inc di
 cmp di, 3
 jb .a
 ret
; ===== PHASE 3 - MEMBER 2 =====
; highway.asm - Phase 2 level: driving, traffic, collisions, time/fuel/score

highway_run:
 call hw_reset
 call clear_kp
.frame:
 call hw_input
 call hw_update
 call hw_render
 call flip
 cmp byte [hw_end], 0
 jne .over
 cmp byte [kpress+K_ESC], 0
 je .frame
 mov byte [kpress+K_ESC], 0
 ret
.over:
 call hw_message
 ret

hw_reset:
 xor ax, ax
 mov [pos], ax
 mov [posfrac], ax
 mov [spdfp], ax
 mov [score], ax
 mov [scorepos], ax
 mov [invuln], ax
 mov [flash], ax
 mov [px], ax
 mov [camx], ax
 mov [ind_l], ax
 mov [ind_r], ax
 mov word [spdcap], SPDMAX
 mov byte [hw_end], 0
 mov byte [lane], 1
 mov byte [patidx], 0
 mov word [timeleft], TIMEMAX
 mov word [fuel], FUELMAX
 xor si, si
.l:
 call car_respawn
 mov di, si
 shl di, 1
 sub word [cpos+di], 700
 inc si
 cmp si, NCARS
 jb .l
 call scen_reset
 ret

hw_input:
 cmp byte [kpress+K_V], 0
 je .h
 mov byte [kpress+K_V], 0
 xor byte [view], 1
.h:
 cmp byte [kpress+K_H], 0
 je .x
 mov byte [kpress+K_H], 0
 xor byte [hudmode], 1
.x:
 ret

approach0:                 ; AX signed value, BX amount -> AX moved toward 0
 cmp ax, 0
 jg .p
 jl .n
 ret
.p:
 sub ax, bx
 jge .r1
 xor ax, ax
.r1:
 ret
.n:
 add ax, bx
 jle .r2
 xor ax, ax
.r2:
 ret

drive_speed:             ; shared by both levels: keys -> spdfp, pos (uses spdcap)
 mov ax, [spdfp]
 cmp byte [keys+K_SPACE], 0
 jne .brake
 cmp byte [keys+K_UP], 0
 jne .up
 cmp byte [keys+K_DOWN], 0
 jne .down
 jmp .fric
.brake:
 mov bx, BRAKE
 call approach0
 jmp .store
.up:
 cmp ax, 0
 jl .upneg
 cmp word [fuel], 0
 je .fric
 add ax, ACCEL
 cmp ax, [spdcap]
 jle .store
 mov ax, [spdcap]
 jmp .store
.upneg:
 mov bx, BRAKE
 call approach0
 jmp .store
.down:
 cmp ax, 0
 jg .fric
 sub ax, ACCEL
 cmp ax, REVMAX
 jge .store
 mov ax, REVMAX
 jmp .store
.fric:
 mov bx, FRIC
 call approach0
.store:
 mov [spdfp], ax
 sar ax, 5
 add ax, [posfrac]
 mov bx, ax
 and ax, 0xFF
 mov [posfrac], ax
 sar bx, 8
 add [pos], bx
 cmp word [pos], 0
 jge .posok
 mov word [pos], 0
 mov word [spdfp], 0
.posok:
 ret

hw_update:
 xor ax, ax
 cmp byte [view], 0
 je .cam
 mov ax, 64
.cam:
 mov [camoff], ax
 cmp word [invuln], 0
 je .i1
 dec word [invuln]
.i1:
 cmp word [flash], 0
 je .i2
 dec word [flash]
.i2:
 cmp byte [kpress+K_LEFT], 0
 je .nl
 mov byte [kpress+K_LEFT], 0
 cmp byte [lane], 0
 je .nl
 dec byte [lane]
 mov word [ind_l], 40
.nl:
 cmp byte [kpress+K_RIGHT], 0
 je .nr
 mov byte [kpress+K_RIGHT], 0
 cmp byte [lane], 2
 je .nr
 inc byte [lane]
 mov word [ind_r], 40
.nr:
 mov bl, [lane]
 xor bh, bh
 shl bx, 1
 mov ax, [laneX+bx]
 mov cx, [px]
 cmp cx, ax
 je .pxok
 jl .pxr
 sub cx, 3
 jmp .pxs
.pxr:
 add cx, 3
.pxs:
 mov [px], cx
.pxok:
 cmp byte [view], 0
 jne .tcam
 mov ax, [px]
 mov [camx], ax
 jmp .spd
.tcam:
 mov ax, [px]
 sub ax, [camx]
 cmp ax, 3
 jg .smooth
 cmp ax, -3
 jl .smooth
 mov ax, [px]
 mov [camx], ax
 jmp .spd
.smooth:
 sar ax, 2
 add [camx], ax
.spd:
 call drive_speed
 mov ax, [spdfp]
 or ax, ax
 jnz .burn
 cmp byte [keys+K_UP], 0
 je .noburn
.burn:
 mov ax, [spdfp]
 or ax, ax
 jns .abs
 neg ax
.abs:
 sar ax, 8
 shr ax, 6
 inc ax
 sub [fuel], ax
 jns .noburn
 mov word [fuel], 0
.noburn:
 dec word [timeleft]
 mov ax, [pos]
 sub ax, [scorepos]
 cmp ax, 16
 jl .nsc
 add word [scorepos], 16
 add word [score], 10
.nsc:
 call hw_cars
 cmp word [pos], GOAL
 jl .t
 mov byte [hw_end], 1
 ret
.t:
 cmp word [timeleft], 0
 jg .f
 mov byte [hw_end], 2
 ret
.f:
 cmp word [fuel], 0
 jg .ok
 mov byte [hw_end], 3
.ok:
 ret

hw_cars:
 xor si, si
.c:
 mov di, si
 shl di, 1
 add word [cpos+di], CARSPD
 mov ax, [cpos+di]
 sub ax, [pos]
 cmp ax, -110
 jl .resp
 cmp ax, 1700
 jg .resp
 cmp word [invuln], 0
 jne .next
 cmp ax, -26
 jl .next
 cmp ax, 30
 jg .next
 mov bl, [clane+si]
 xor bh, bh
 shl bx, 1
 mov ax, [laneX+bx]
 sub ax, [px]
 jns .abs
 neg ax
.abs:
 cmp ax, 28
 jge .next
 call hw_hit
.resp:
 call car_respawn
.next:
 inc si
 cmp si, NCARS
 jb .c
 ret

hw_hit:
 mov word [spdfp], 0
 mov ax, [score]
 sub ax, COLLPEN
 jns .s
 xor ax, ax
.s:
 mov [score], ax
 mov word [invuln], 90
 mov word [flash], 6
 ret

car_respawn:               ; SI = car index
 push ax
 push bx
 push di
 mov bl, [patidx]
 xor bh, bh
 mov di, bx
 shl di, 1
 mov ax, [pat_gap+di]
 add ax, [pos]
 add ax, 1000
 mov di, si
 shl di, 1
 mov [cpos+di], ax
 mov al, [pat_lane+bx]
 mov [clane+si], al
 inc byte [patidx]
 and byte [patidx], 7
 pop di
 pop bx
 pop ax
 ret

; ---------------- rendering ----------------
hw_render:
 mov es, [bufseg]
 mov word [maxdy], 106
 call draw_sky
 call hw_draw_rows
 call scen_highway
 call hw_draw_cars
 cmp byte [view], 0
 jne .tpp
 call draw_cockpit
 jmp .hud
.tpp:
 call draw_player_car
 call draw_dash_strip
.hud:
 call hud_select
draw_flash:
 cmp word [flash], 0
 je .nf
 mov si, C_RED
 xor ax, ax
 xor bx, bx
 mov cx, SCRW
 mov dx, 3
 call fillrect
 mov bx, 197
 call fillrect
 xor bx, bx
 mov cx, 3
 mov dx, 200
 call fillrect
 mov ax, 317
 call fillrect
.nf:
 ret

hw_draw_rows:
 mov word [row_dy], 1
.r:
 mov cx, [row_dy]
 mov ax, 6160
 xor dx, dx
 div cx
 add ax, [pos]
 mov [row_ph], ax
 mov bx, HZ
 add bx, [row_dy]
 mov [row_y], bx
 mov si, C_GRASS1
 test ax, 0x80
 jz .g1
 mov si, C_GRASS2
 jmp .g
.g1:
 test ax, 0x20
 jz .g
 mov si, C_GRASS3
.g:
 xor ax, ax
 mov cx, SCRW
 mov dx, 1
 call fillrect
 mov cx, [row_dy]
 mov ax, -54
 sub ax, [camx]
 call proj_x
 mov [row_xl], ax
 mov cx, [row_dy]
 mov ax, 54
 sub ax, [camx]
 call proj_x
 mov [row_xr], ax
 mov ax, [row_dy]
 mov bx, 3
 mul bx
 mov bx, 40
 div bx
 or ax, ax
 jnz .w
 mov ax, 1
.w:
 mov [row_w], ax
 mov cx, [row_dy]
 mov ax, -64
 sub ax, [camx]
 call proj_x
 mov bx, ax
 mov cx, [row_dy]
 mov ax, 64
 sub ax, [camx]
 call proj_x
 sub ax, bx
 mov cx, ax
 mov ax, bx
 mov bx, [row_y]
 mov dx, 1
 mov si, C_SHOULD
 call fillrect
 mov ax, [row_xl]
 mov cx, [row_xr]
 sub cx, ax
 mov bx, [row_y]
 mov dx, 1
 mov si, C_ROAD1
 test word [row_ph], 0x100
 jz .rd
 mov si, C_ROAD2
.rd:
 call fillrect
 mov ax, [row_xl]
 mov cx, [row_w]
 mov si, C_WHITE
 call fillrect
 mov ax, [row_xr]
 sub ax, [row_w]
 call fillrect
 mov ax, [row_dy]
 mov cx, 3
 mul cx
 shr ax, 4
 jnz .rh
 mov ax, 1
.rh:
 mov [row_rh], ax
 mov word [row_rc], C_METAL
 test word [row_ph], 0x18
 jnz .rcol
 mov word [row_rc], C_METALD
.rcol:
 mov cx, [row_dy]
 mov ax, -68
 sub ax, [camx]
 call proj_x
 mov bx, [row_y]
 sub bx, [row_rh]
 inc bx
 mov cx, [row_w]
 inc cx
 mov dx, [row_rh]
 mov si, [row_rc]
 call fillrect
 mov cx, [row_dy]
 mov ax, 68
 sub ax, [camx]
 call proj_x
 mov cx, [row_w]
 inc cx
 call fillrect
 test word [row_ph], 0x20
 jz .nodash
 mov ax, -18
 sub ax, [camx]
 mov cx, [row_dy]
 call proj_x
 mov dx, [row_w]
 shr dx, 1
 sub ax, dx
 mov cx, [row_w]
 mov dx, 1
 call fillrect
 mov ax, 18
 sub ax, [camx]
 mov cx, [row_dy]
 call proj_x
 mov dx, [row_w]
 shr dx, 1
 sub ax, dx
 mov cx, [row_w]
 mov dx, 1
 call fillrect
.nodash:
 inc word [row_dy]
 mov ax, [row_dy]
 cmp ax, [maxdy]
 jbe .r
 xor ax, ax
 mov bx, HZ+1
 mov cx, SCRW
 mov dx, 2
 mov si, C_HAZE
 call fillrect
 ret

hw_draw_cars:              ; far to near
 mov byte [dc_mask], 0
.next:
 xor bx, bx
 mov dx, -32768
 mov di, -1
.scan:
 mov al, 1
 mov cl, bl
 shl al, cl
 test [dc_mask], al
 jnz .skip
 mov bp, bx
 shl bp, 1
 mov ax, [cpos+bp]
 sub ax, [pos]
 cmp ax, dx
 jle .skip
 mov dx, ax
 mov di, bx
.skip:
 inc bx
 cmp bx, NCARS
 jb .scan
 cmp di, -1
 je .done
 mov cx, di
 mov al, 1
 shl al, cl
 or [dc_mask], al
 call draw_one_car
 jmp .next
.done:
 ret

draw_one_car:              ; DI = car index, DX = rel depth (1/8 m)
 pusha
 add dx, [camoff]
 cmp dx, 40
 jl .out
 cmp dx, 1300
 jg .out
 mov cx, dx
 mov ax, 6160
 xor dx, dx
 div cx
 mov [dc_dy], ax
 mov bl, [clane+di]
 xor bh, bh
 shl bx, 1
 mov ax, [laneX+bx]
 sub ax, [camx]
 mov cx, [dc_dy]
 call proj_x
 mov [dc_x], ax
 mov ax, [dc_dy]
 mov bx, 18
 mul bx
 mov bx, 40
 div bx
 cmp ax, 3
 jge .w
 mov ax, 3
.w:
 mov [dc_w], ax
 mov ax, [dc_dy]
 mov bx, 13
 mul bx
 mov bx, 40
 div bx
 cmp ax, 2
 jge .h
 mov ax, 2
.h:
 mov dx, ax
 mov bx, HZ
 add bx, [dc_dy]
 mov ax, [dc_x]
 mov cx, [dc_w]
 xor si, si
 mov si, di
 mov al, [carcol+si]
 xor ah, ah
 mov si, ax
 mov ax, [dc_x]
 call draw_car_rear
.out:
 popa
 ret

hw_message:
 mov al, [hw_end]
 mov si, txt_win
 mov di, txt_win2
 cmp al, 1
 je .go
 mov si, txt_timeup
 mov di, txt_fail2
 cmp al, 2
 je .go
 mov si, txt_fuelout
.go:
 mov byte [mb_score], 1
 call msgbox
 mov byte [mb_score], 0
 ret

; scenery.asm - environment: city blocks with side walls, trees and lamp posts (highway);
; skyline, trees, hedge and fence (parking). Always on.
BLDK equ 160
BLDL equ 100               ; building depth (1/8 m)

%macro LDB 2
 mov al, [btype+bx+%2]
 xor ah, ah
 mov [%1], ax
%endmacro

scen_reset:
 xor si, si
.l:
 mov ax, si
 mov dx, BLDK
 mul dx
 add ax, 100
 mov bx, si
 shl bx, 1
 mov [bld_z+bx], ax
 inc si
 cmp si, NBLD
 jb .l
 mov byte [bld_first], 0
 ret

scen_highway:              ; call after the ground rows, before the traffic
 pusha
.rec:
 mov bl, [bld_first]
 xor bh, bh
 mov si, bx
 shl si, 1
 mov ax, [bld_z+si]
 sub ax, [pos]
 cmp ax, -40
 jge .go
 add word [bld_z+si], NBLD*BLDK
 inc bl
 and bl, NBLD-1
 mov [bld_first], bl
 jmp .rec
.go:
 mov di, NBLD-1
.k:
 mov ax, di
 add al, [bld_first]
 and ax, NBLD-1
 call scen_slot
 dec di
 jns .k
 popa
 ret

scen_slot:                 ; AX = slot index: trees, one block each side, lamp posts
 pusha
 mov [bld_i], ax
 mov bx, ax
 shl bx, 1
 mov ax, [bld_z+bx]
 sub ax, [pos]
 add ax, [camoff]
 mov [sl_rel], ax
 add ax, 140
 mov bx, 115
 call scen_tree
 mov ax, [sl_rel]
 add ax, 120
 mov bx, -120
 call scen_tree
 mov word [bd_s], 0
 call scen_side
 mov word [bd_s], 1
 call scen_side
 mov ax, [sl_rel]
 add ax, 80
 mov bx, -74
 call scen_lamp
 mov ax, [sl_rel]
 add ax, 80
 mov bx, 74
 call scen_lamp
 popa
 ret

fh_of:                     ; AX = row dy -> AX = storey height in px (>= 1)
 push dx
 mov dx, 3
 mul dx
 shr ax, 2
 jnz .k
 inc ax
.k:
 pop dx
 ret

lerp:                      ; AX=v0 BX=v1 CX=t SI=n -> AX = v0 + (v1-v0)*t/n
 push bx
 push dx
 sub bx, ax
 push ax
 mov ax, bx
 imul cx
 idiv si
 pop bx
 add ax, bx
 pop dx
 pop bx
 ret

scen_side:                 ; [bd_s] 0 = left block, 1 = right block; uses [sl_rel]
 pusha
 mov ax, [sl_rel]
 cmp ax, 58
 jl .out
 mov cx, ax
 mov ax, 6160
 xor dx, dx
 div cx
 mov [bd_dyn], ax
 call fh_of
 mov [bd_fhn], ax
 mov ax, [sl_rel]
 add ax, BLDL
 mov cx, ax
 mov ax, 6160
 xor dx, dx
 div cx
 mov [bd_dyf], ax
 call fh_of
 mov [bd_fhf], ax
 mov ax, [bld_i]
 mov bx, [bd_s]
 shl bx, 1
 add bx, [bd_s]
 add ax, bx
 and ax, NBLD-1
 mov bx, ax
 mov al, [bnf+bx]
 xor ah, ah
 mov [bd_nf], ax
 shl bx, 2
 LDB bd_wall, 0
 LDB bd_shd, 1
 LDB bd_win, 2
 LDB bd_kind, 3
 mov bx, [bd_s]
 shl bx, 1
 mov ax, [bxa_t+bx]
 sub ax, [camx]
 mov cx, [bd_dyn]
 call proj_x
 mov [bd_x1], ax
 mov ax, [bxb_t+bx]
 sub ax, [camx]
 mov cx, [bd_dyn]
 call proj_x
 sub ax, [bd_x1]
 mov [bd_w], ax
 mov ax, [bxi_t+bx]
 sub ax, [camx]
 push ax
 mov cx, [bd_dyn]
 call proj_x
 mov [bd_xn], ax
 pop ax
 mov cx, [bd_dyf]
 call proj_x
 mov [bd_xf], ax
 cmp word [bd_s], 0
 jne .rc
 cmp ax, 0
 jle .out
 jmp .ok
.rc:
 cmp ax, SCRW
 jge .out
.ok:
 mov ax, [bd_fhn]
 mul word [bd_nf]
 mov [bd_hn], ax
 mov ax, [bd_fhf]
 mul word [bd_nf]
 mov [bd_hf], ax
 mov ax, [bd_dyn]
 add ax, HZ
 mov [bd_ybn], ax
 sub ax, [bd_hn]
 mov [bd_ytn], ax
 mov ax, [bd_dyf]
 add ax, HZ
 mov [bd_ybf], ax
 sub ax, [bd_hf]
 mov [bd_ytf], ax
 mov ax, [bd_xf]
 sub ax, [bd_xn]
 jge .pos
 neg ax
.pos:
 mov [sw_n], ax
 or ax, ax
 jz .face
 mov ax, [bd_xn]
 mov bx, [bd_xf]
 cmp ax, bx
 jle .xs
 mov ax, bx
.xs:
 mov [sw_xs], ax
 mov word [sw_k], 0
.sc:
 mov cx, [sw_k]
 cmp word [bd_s], 0
 je .tn
 mov cx, [sw_n]
 sub cx, [sw_k]
.tn:
 mov si, [sw_n]
 mov ax, [bd_ybn]
 mov bx, [bd_ybf]
 call lerp
 mov [sw_yb], ax
 mov ax, [bd_ytn]
 mov bx, [bd_ytf]
 call lerp
 mov bx, ax
 mov dx, [sw_yb]
 sub dx, ax
 mov ax, [sw_xs]
 add ax, [sw_k]
 mov cx, 2
 mov si, [bd_shd]
 call fillrect
 add word [sw_k], 2
 mov ax, [sw_k]
 cmp ax, [sw_n]
 jb .sc
.face:
 mov ax, [bd_x1]
 mov bx, [bd_ytn]
 mov cx, [bd_w]
 mov dx, [bd_hn]
 mov si, [bd_wall]
 call fillrect
 cmp word [bd_fhn], 3
 jb .out
 mov dx, [bd_fhn]
 shr dx, 2
 jnz .pp
 inc dx
.pp:
 mov si, [bd_shd]
 call fillrect
 cmp word [bd_fhn], 6
 jb .gf
 mov ax, [bd_w]
 shr ax, 2
 mov cx, ax
 add ax, [bd_x1]
 mov bx, [bd_ytn]
 mov dx, [bd_fhn]
 shr dx, 2
 sub bx, dx
 mov si, C_METALD
 call fillrect
.gf:
 mov ax, [bd_x1]
 mov bx, [bd_ybn]
 sub bx, [bd_fhn]
 mov cx, [bd_w]
 mov dx, [bd_fhn]
 mov si, [bd_shd]
 call fillrect
 cmp word [bd_fhn], 5
 jb .win
 mov dx, [bd_fhn]
 shr dx, 2
 mov si, C_AWN
 call fillrect
 mov cx, [bd_w]
 mov ax, cx
 shr ax, 3
 mov dx, ax
 shl dx, 1
 sub cx, dx
 add ax, [bd_x1]
 mov dx, [bd_fhn]
 shr dx, 1
 mov bx, [bd_ybn]
 sub bx, dx
 mov si, [bd_fhn]
 shr si, 3
 sub bx, si
 mov si, C_GLASSL
 call fillrect
.win:
 cmp word [bd_fhn], 4
 jb .out
 mov ax, [bd_w]
 xor dx, dx
 mov cx, 10
 div cx
 mov [bd_w10], ax
 mov di, 1
.fl:
 cmp di, [bd_nf]
 jae .out
 mov ax, di
 inc ax
 mul word [bd_fhn]
 mov bx, [bd_ybn]
 sub bx, ax
 mov ax, [bd_fhn]
 shr ax, 2
 add bx, ax
 mov [bd_wy], bx
 mov ax, [bd_fhn]
 shr ax, 1
 mov [bd_wh], ax
 cmp word [bd_kind], 1
 je .band
 mov word [bd_k], 0
.col:
 mov ax, [bd_k]
 mov cx, ax
 shl ax, 1
 add ax, cx
 inc ax
 mul word [bd_w10]
 add ax, [bd_x1]
 push ax
 mov ax, di
 shl ax, 2
 add ax, di
 add ax, [bd_k]
 mov cx, [bd_k]
 shl cx, 1
 add ax, cx
 sub ax, [bld_i]
 mov cx, [bd_s]
 shl cx, 1
 add ax, cx
 and ax, 7
 mov si, [bd_win]
 cmp ax, 3
 jae .cs
 mov si, C_GLASSL
 or ax, ax
 jnz .cs
 mov si, C_WINLIT
.cs:
 pop ax
 mov bx, [bd_wy]
 mov cx, [bd_w10]
 shl cx, 1
 mov dx, [bd_wh]
 call fillrect
 inc word [bd_k]
 cmp word [bd_k], 3
 jb .col
 jmp .nxf
.band:
 mov ax, [bd_w10]
 shr ax, 1
 add ax, [bd_x1]
 mov cx, [bd_w]
 sub cx, [bd_w10]
 mov bx, [bd_wy]
 mov dx, [bd_wh]
 mov si, [bd_win]
 test di, 1
 jz .bc
 mov si, C_GLASSL
.bc:
 call fillrect
.nxf:
 inc di
 jmp .fl
.out:
 popa
 ret

scen_tree:                 ; AX = rel depth (1/8 m), BX = world X (dm)
 pusha
 cmp ax, 58
 jl .out
 mov cx, ax
 mov ax, 6160
 xor dx, dx
 div cx
 mov [tr_dy], ax
 mov ax, bx
 sub ax, [camx]
 mov cx, [tr_dy]
 call proj_x
 mov [tr_x], ax
 mov ax, [tr_dy]
 mov cx, 11
 mul cx
 mov cx, 20
 div cx
 cmp ax, 2
 jae .r
 mov ax, 2
.r:
 mov [tr_r], ax
 mov ax, [tr_x]
 sub ax, [tr_r]
 mov bx, HZ
 add bx, [tr_dy]
 mov cx, [tr_r]
 shl cx, 1
 mov dx, [tr_r]
 shr dx, 3
 jnz .sh
 inc dx
.sh:
 mov si, C_DKGREEN
 call fillrect
 mov ax, [tr_dy]
 shr ax, 3
 jnz .tw
 mov ax, 1
.tw:
 mov [tr_w], ax
 mov ax, [tr_dy]
 shr ax, 1
 mov [tr_h], ax
 mov ax, [tr_w]
 shr ax, 1
 mov cx, [tr_x]
 sub cx, ax
 mov ax, cx
 mov bx, HZ
 add bx, [tr_dy]
 sub bx, [tr_h]
 mov cx, [tr_w]
 mov dx, [tr_h]
 mov si, C_TRUNK
 call fillrect
 mov ax, [tr_r]
 shr ax, 1
 mov bx, [tr_r]
 shr bx, 3
 add bx, ax
 mov ax, HZ
 add ax, [tr_dy]
 sub ax, [tr_h]
 sub ax, bx
 mov [tr_cy], ax
 mov ax, [tr_x]
 mov bx, [tr_cy]
 mov cx, [tr_r]
 mov si, C_LEAF1
 call fillcircle
 cmp cx, 4
 jb .out
 mov dx, cx
 shr dx, 2
 sub ax, dx
 sub bx, dx
 sub cx, dx
 mov si, C_LEAF2
 call fillcircle
 cmp word [tr_r], 8
 jb .out
 mov ax, [tr_x]
 mov bx, [tr_cy]
 mov dx, [tr_r]
 shr dx, 1
 sub ax, dx
 sub bx, dx
 shr dx, 1
 mov cx, dx
 mov si, C_LEAF3
 call fillcircle
.out:
 popa
 ret

scen_lamp:                 ; AX = rel depth, BX = world X (+-74)
 pusha
 cmp ax, 58
 jl .out
 mov [tr_w], bx
 mov cx, ax
 mov ax, 6160
 xor dx, dx
 div cx
 mov [tr_dy], ax
 mov ax, [tr_w]
 sub ax, [camx]
 mov cx, [tr_dy]
 call proj_x
 mov [tr_x], ax
 mov ax, [tr_dy]
 shr ax, 4
 jnz .pw
 mov ax, 1
.pw:
 mov [tr_r], ax
 mov ax, [tr_dy]
 mov cx, 7
 mul cx
 shr ax, 2
 mov [tr_h], ax
 mov bx, HZ
 add bx, [tr_dy]
 sub bx, [tr_h]
 mov [tr_cy], bx
 mov ax, [tr_r]
 shr ax, 1
 mov cx, [tr_x]
 sub cx, ax
 mov ax, cx
 mov cx, [tr_r]
 mov dx, [tr_h]
 mov si, C_METAL
 call fillrect
 mov ax, [tr_dy]
 mov cx, 3
 mul cx
 shr ax, 3
 inc ax
 mov [tr_h], ax
 mov ax, [tr_x]
 cmp word [tr_w], 0
 jl .arm
 sub ax, [tr_h]
.arm:
 mov bx, [tr_cy]
 mov cx, [tr_h]
 mov dx, [tr_r]
 mov si, C_METAL
 call fillrect
 mov ax, [tr_x]
 cmp word [tr_w], 0
 jl .head
 sub ax, [tr_h]
 jmp .hd
.head:
 add ax, [tr_h]
 sub ax, 2
.hd:
 add bx, [tr_r]
 mov cx, 2
 mov dx, [tr_r]
 mov si, C_WINLIT
 call fillrect
.out:
 popa
 ret

scen_parking:              ; skyline, trees, hedge and fence along the horizon
 pusha
 mov ax, [camx]
 sar ax, 2
 mov [sp_bx], ax
 xor di, di
.b:
 mov ax, di
 mov dx, 54
 mul dx
 sub ax, 12
 sub ax, [sp_bx]
 mov [sp_by], ax
 mov bl, [pkb_h+di]
 xor bh, bh
 mov dx, bx
 mov bx, HZ
 sub bx, dx
 mov [tr_cy], bx
 mov cx, 48
 mov si, 0
 mov al, [pkb_c+di]
 xor ah, ah
 mov si, ax
 mov ax, [sp_by]
 call fillrect
 mov dx, 2
 mov si, C_CONCD
 call fillrect
 mov bx, [tr_cy]
 add bx, 4
.wy:
 cmp bx, HZ-14
 jge .wd
 mov ax, [sp_by]
 add ax, 5
 mov cx, 3
 mov dx, 3
 mov si, C_GLASSL
 mov bp, 5
.wx:
 call fillrect
 add ax, 8
 dec bp
 jnz .wx
 add bx, 6
 jmp .wy
.wd:
 inc di
 cmp di, 7
 jb .b
 xor di, di
.t:
 mov ax, di
 mov dx, 48
 mul dx
 sub ax, 24
 sub ax, [sp_bx]
 mov [sp_by], ax
 mov bx, HZ-14
 sub ax, 2
 mov cx, 4
 mov dx, 14
 mov si, C_TRUNK
 call fillrect
 mov ax, [sp_by]
 mov bx, HZ-22
 mov cx, 10
 mov si, C_LEAF1
 call fillcircle
 sub ax, 2
 sub bx, 3
 mov cx, 7
 mov si, C_LEAF2
 call fillcircle
 sub ax, 2
 sub bx, 2
 mov cx, 3
 mov si, C_LEAF3
 call fillcircle
 inc di
 cmp di, 9
 jb .t
 xor ax, ax
 mov bx, HZ-9
 mov cx, SCRW
 mov dx, 10
 mov si, C_DKGREEN
 call fillrect
 mov ax, [sp_bx]
 neg ax
 and ax, 3
 mov bx, HZ-8
 mov cx, 2
 mov dx, 2
 mov si, C_LEAF2
.h:
 call fillrect
 add ax, 5
 xor bx, 3
 cmp ax, SCRW
 jb .h
 xor ax, ax
 mov bx, HZ-7
 mov cx, SCRW
 mov dx, 2
 mov si, C_CREAM
 call fillrect
 mov bx, HZ-2
 call fillrect
 mov ax, [sp_bx]
 neg ax
 and ax, 7
.p:
 mov bx, HZ-9
 mov cx, 2
 mov dx, 10
 mov si, C_CREAM
 call fillrect
 add ax, 8
 cmp ax, SCRW
 jb .p
 popa
 ret

; parking.asm - Phase 3 level: free steering, bay "P", cones, parked cars, parking sensor
; World: X in decimetres, Z = pos in 1/8 m. Player box: half width 9 dm, half length 16 units.
NOBJ equ 6
BAYZ equ 1200              ; near edge of the bay (Z)
BAYL equ 52                ; bay depth (units)
BAYW equ 18                ; bay half width (dm)
PKMAX equ 3840             ; speed cap in the car park (15 km/h)

parking_run:
 call pk_reset
 call clear_kp
.frame:
 call hw_input
 call pk_update
 call pk_render
 call flip
 cmp byte [pk_done], 0
 jne .done
 cmp byte [kpress+K_ESC], 0
 je .frame
 mov byte [kpress+K_ESC], 0
 ret
.done:
 mov byte [mb_score], 1
 mov si, txt_parked
 mov di, txt_parked2
 call msgbox
 mov byte [mb_score], 0
 ret

pk_reset:
 xor ax, ax
 mov [posfrac], ax
 mov [spdfp], ax
 mov [score], ax
 mov [invuln], ax
 mov [flash], ax
 mov [px], ax
 mov [camx], ax
 mov [pk_still], ax
 mov [ind_l], ax
 mov [ind_r], ax
 mov byte [pk_done], 0
 mov byte [lane], 1
 mov word [pos], 1000
 mov word [spdcap], PKMAX
 mov word [fuel], FUELMAX
 ret

pk_update:
 xor ax, ax
 cmp byte [view], 0
 je .cam
 mov ax, 64
.cam:
 mov [camoff], ax
 cmp word [invuln], 0
 je .i1
 dec word [invuln]
.i1:
 cmp word [flash], 0
 je .i2
 dec word [flash]
.i2:
 mov ax, [pos]
 mov [ppos], ax
 mov ax, [px]
 mov [ppx], ax
 cmp byte [kpress+K_LEFT], 0
 je .il
 mov byte [kpress+K_LEFT], 0
 mov word [ind_l], 40
.il:
 cmp byte [kpress+K_RIGHT], 0
 je .ir
 mov byte [kpress+K_RIGHT], 0
 mov word [ind_r], 40
.ir:
 cmp word [spdfp], 0
 je .ns
 cmp byte [keys+K_LEFT], 0
 je .nl
 sub word [px], 2
.nl:
 cmp byte [keys+K_RIGHT], 0
 je .ns
 add word [px], 2
.ns:
 cmp word [px], -120
 jge .c1
 mov word [px], -120
.c1:
 cmp word [px], 120
 jle .c2
 mov word [px], 120
.c2:
 mov ax, [px]
 mov [camx], ax
 mov byte [lane], 1
 cmp ax, -18
 jge .l1
 mov byte [lane], 0
.l1:
 cmp ax, 18
 jle .l2
 mov byte [lane], 2
.l2:
 call drive_speed
 call pk_collide
 jnc .nc
 mov word [spdfp], 0
 cmp word [invuln], 0
 jne .bk
 call hw_hit
.bk:
 mov ax, [ppos]
 mov [pos], ax
 mov ax, [ppx]
 mov [px], ax
.nc:
 cmp word [spdfp], 0
 jne .np
 mov ax, [px]
 cmp ax, -9
 jl .np
 cmp ax, 9
 jg .np
 mov ax, [pos]
 cmp ax, BAYZ+16
 jl .np
 cmp ax, BAYZ+BAYL-16
 jg .np
 inc word [pk_still]
 cmp word [pk_still], 30
 jb .out
 mov byte [pk_done], 1
 ret
.np:
 mov word [pk_still], 0
.out:
 ret

pk_collide:                ; CF=1 if the player box overlaps an object
 xor di, di
.l:
 mov bx, di
 shl bx, 1
 mov ax, [px]
 sub ax, [obj_x+bx]
 jns .a
 neg ax
.a:
 mov dl, [obj_hw+di]
 xor dh, dh
 add dx, 9
 cmp ax, dx
 jge .next
 mov ax, [pos]
 sub ax, [obj_z+bx]
 jns .b
 neg ax
.b:
 mov dl, [obj_hl+di]
 xor dh, dh
 add dx, 16
 cmp ax, dx
 jge .next
 stc
 ret
.next:
 inc di
 cmp di, NOBJ
 jb .l
 clc
 ret

pk_sensor_calc:            ; [pk_dist] = distance (dm) to the nearest object
 mov word [pk_dist], 999
 xor di, di
.l:
 mov bx, di
 shl bx, 1
 mov ax, [px]
 sub ax, [obj_x+bx]
 jns .a
 neg ax
.a:
 mov dl, [obj_hw+di]
 xor dh, dh
 sub ax, dx
 sub ax, 9
 mov cx, ax
 mov ax, [pos]
 sub ax, [obj_z+bx]
 jns .b
 neg ax
.b:
 mov dl, [obj_hl+di]
 xor dh, dh
 sub ax, dx
 sub ax, 16
 mov dx, ax
 shl ax, 2
 add ax, dx
 sar ax, 2
 cmp ax, cx
 jge .m
 mov ax, cx
.m:
 cmp ax, 0
 jge .p
 xor ax, ax
.p:
 cmp ax, [pk_dist]
 jge .n
 mov [pk_dist], ax
.n:
 inc di
 cmp di, NOBJ
 jb .l
 ret

; ---------------- rendering ----------------
pk_render:
 mov es, [bufseg]
 call draw_sky
 call scen_parking
 call pk_ground
 call pk_wall
 call pk_bay
 call pk_draw_objs
 cmp byte [view], 0
 jne .tpp
 call draw_cockpit
 jmp .hud
.tpp:
 call draw_player_car
 call draw_dash_strip
.hud:
 cmp byte [hudmode], 0
 jne .o
 call hud_bottom
 jmp .t
.o:
 call hud_orig
.t:
 SETTXT C_YELLOW, 1
 mov ax, 8
 mov bx, 6
 mov si, txt_score
 call print_str
 mov dx, [score]
 mov ax, 56
 mov bx, 6
 call print_num_nz
 call pk_sensor_draw
 call pk_banner
 call draw_flash
 ret

pk_ground:                 ; asphalt with world-fixed grit (no banding)
 mov word [row_dy], 1
.r:
 mov cx, [row_dy]
 mov ax, 6160
 xor dx, dx
 div cx
 add ax, [pos]
 mov [row_ph], ax
 xor ax, ax
 mov bx, HZ
 add bx, [row_dy]
 mov [row_y], bx
 mov cx, SCRW
 mov dx, 1
 mov si, C_ROAD1
 call fillrect
 mov ax, [row_ph]
 mov dx, 37
 mul dx
 and ax, 255
 sub ax, 128
 sub ax, [camx]
 mov cx, [row_dy]
 call proj_x
 mov cx, [row_dy]
 shr cx, 4
 inc cx
 mov bx, [row_y]
 mov dx, 1
 mov si, C_ROAD2
 call fillrect
 mov ax, [row_ph]
 mov dx, 91
 mul dx
 and ax, 255
 sub ax, 128
 sub ax, [camx]
 mov cx, [row_dy]
 call proj_x
 mov cx, [row_dy]
 shr cx, 5
 inc cx
 mov bx, [row_y]
 mov si, C_SHOULD
 call fillrect
 inc word [row_dy]
 cmp word [row_dy], 106
 jbe .r
 ret

pk_wall:                   ; concrete wall behind the bays
 pusha
 mov ax, BAYZ+BAYL+10
 sub ax, [pos]
 add ax, [camoff]
 cmp ax, 58
 jl .out
 mov cx, ax
 mov ax, 6160
 xor dx, dx
 div cx
 mov [tr_dy], ax
 mov ax, -150
 sub ax, [camx]
 mov cx, [tr_dy]
 call proj_x
 mov [tr_x], ax
 mov ax, 150
 sub ax, [camx]
 mov cx, [tr_dy]
 call proj_x
 sub ax, [tr_x]
 mov [tr_w], ax
 mov ax, [tr_dy]
 mov cx, 11
 mul cx
 shr ax, 4
 jnz .h
 mov ax, 1
.h:
 mov [tr_h], ax
 mov bx, HZ
 add bx, [tr_dy]
 sub bx, ax
 mov [tr_cy], bx
 mov ax, [tr_x]
 mov cx, [tr_w]
 mov dx, [tr_h]
 mov si, C_SAND
 call fillrect
 mov dx, [tr_h]
 shr dx, 3
 jnz .c
 inc dx
.c:
 mov si, C_CREAM
 call fillrect
 mov bx, HZ
 add bx, [tr_dy]
 mov dx, [tr_h]
 shr dx, 3
 jnz .b
 inc dx
.b:
 sub bx, dx
 mov si, C_SANDD
 call fillrect
 mov di, -150
 mov bp, 7
.pl:
 mov ax, di
 sub ax, [camx]
 mov cx, [tr_dy]
 call proj_x
 mov cx, [tr_dy]
 shr cx, 3
 inc cx
 mov bx, [tr_cy]
 mov dx, [tr_h]
 mov si, C_SANDD
 call fillrect
 add di, 50
 dec bp
 jnz .pl
.out:
 popa
 ret

pk_bay:                    ; floor trapezoid, white border, big "P"
 pusha
 mov ax, BAYZ
 sub ax, [pos]
 add ax, [camoff]
 mov [bay_rn], ax
 add ax, BAYL
 cmp ax, 58
 jl .out
 mov cx, ax
 mov ax, 6160
 xor dx, dx
 div cx
 mov [bay_df], ax
 mov ax, [bay_rn]
 cmp ax, 58
 jge .n
 mov ax, 58
.n:
 mov cx, ax
 mov ax, 6160
 xor dx, dx
 div cx
 mov [bay_dn], ax
 mov ax, [bay_df]
 mov [row_dy], ax
.r:
 mov cx, [row_dy]
 mov ax, -BAYW
 sub ax, [camx]
 call proj_x
 mov [row_xl], ax
 mov cx, [row_dy]
 mov ax, BAYW
 sub ax, [camx]
 call proj_x
 mov [row_xr], ax
 mov ax, [row_xl]
 mov cx, [row_xr]
 sub cx, ax
 mov bx, HZ
 add bx, [row_dy]
 mov dx, 1
 mov si, C_DKGREEN
 call fillrect
 mov si, C_WHITE
 mov ax, [row_dy]
 cmp ax, [bay_df]
 je .edge
 cmp ax, [bay_dn]
 jne .side
.edge:
 mov ax, [row_xl]
 mov cx, [row_xr]
 sub cx, ax
 call fillrect
.side:
 mov cx, [row_dy]
 shr cx, 4
 inc cx
 mov ax, [row_xl]
 call fillrect
 mov ax, [row_xr]
 sub ax, cx
 call fillrect
 mov di, bay_lx
 mov bp, 4
.nl:
 mov ax, [di]
 sub ax, [camx]
 mov cx, [row_dy]
 call proj_x
 mov cx, [row_dy]
 shr cx, 4
 inc cx
 mov bx, HZ
 add bx, [row_dy]
 mov dx, 1
 mov si, C_WHITE
 call fillrect
 add di, 2
 dec bp
 jnz .nl
 mov ax, [row_dy]
 cmp ax, [bay_df]
 jne .nf
 mov ax, -90
 sub ax, [camx]
 mov cx, [row_dy]
 call proj_x
 mov [tr_x], ax
 mov ax, 90
 sub ax, [camx]
 mov cx, [row_dy]
 call proj_x
 sub ax, [tr_x]
 mov cx, ax
 mov ax, [tr_x]
 mov bx, HZ
 add bx, [row_dy]
 mov dx, 1
 mov si, C_WHITE
 call fillrect
.nf:
 inc word [row_dy]
 mov ax, [row_dy]
 cmp ax, [bay_dn]
 jbe .r
 mov di, ws_x
 mov bp, 4
.ws:
 mov ax, [di]
 sub ax, 12
 sub ax, [camx]
 mov cx, [bay_df]
 call proj_x
 mov [tr_x], ax
 mov ax, [di]
 add ax, 12
 sub ax, [camx]
 mov cx, [bay_df]
 call proj_x
 sub ax, [tr_x]
 mov cx, ax
 mov dx, [bay_df]
 shr dx, 3
 jnz .wh
 inc dx
.wh:
 mov bx, HZ
 add bx, [bay_df]
 sub bx, dx
 mov ax, [tr_x]
 mov si, C_CONC
 call fillrect
 mov dx, 1
 mov si, C_LGRAY
 call fillrect
 add di, 2
 dec bp
 jnz .ws
 mov ax, [bay_rn]
 add ax, BAYL/2
 cmp ax, 58
 jl .out
 mov cx, ax
 mov ax, 6160
 xor dx, dx
 div cx
 mov bx, ax
 mov cx, 1
 cmp bx, 18
 jb .sc
 mov cx, 2
 cmp bx, 34
 jb .sc
 mov cx, 3
 cmp bx, 52
 jb .sc
 mov cx, 4
.sc:
 mov [tscl], cx
 mov word [tcol], C_WHITE
 shl cx, 2
 mov [dc_w], cx
 mov cx, bx
 mov ax, [camx]
 neg ax
 call proj_x
 sub ax, [dc_w]
 mov bx, HZ
 add bx, cx
 sub bx, [dc_w]
 mov dl, 'P'
 call putc
.out:
 popa
 ret

pk_draw_objs:              ; static order = far to near
 xor di, di
.l:
 call pk_draw_obj
 inc di
 cmp di, NOBJ
 jb .l
 ret

pk_draw_obj:               ; DI = object index
 pusha
 mov bx, di
 shl bx, 1
 mov ax, [obj_z+bx]
 sub ax, [pos]
 add ax, [camoff]
 cmp ax, 58
 jl .out
 mov cx, ax
 mov ax, 6160
 xor dx, dx
 div cx
 mov [dc_dy], ax
 mov ax, [obj_x+bx]
 sub ax, [camx]
 mov cx, [dc_dy]
 call proj_x
 mov [dc_x], ax
 mov bl, [obj_hw+di]
 xor bh, bh
 shl bx, 1
 mov ax, [dc_dy]
 mul bx
 mov bx, 40
 div bx
 cmp ax, 2
 jge .w
 mov ax, 2
.w:
 mov [dc_w], ax
 mov bl, [obj_t+di]
 xor bh, bh
 mov bl, [hf_tab+bx]
 xor bh, bh
 mov ax, [dc_dy]
 mul bx
 mov bx, 40
 div bx
 cmp ax, 2
 jge .h
 mov ax, 2
.h:
 mov [dc_h], ax
 cmp byte [obj_t+di], 0
 jne .other
 mov bl, [obj_c+di]
 xor bh, bh
 mov si, bx
 mov ax, [dc_x]
 mov bx, HZ
 add bx, [dc_dy]
 mov cx, [dc_w]
 mov dx, [dc_h]
 call draw_car_rear
 jmp .out
.other:
 mov ax, [dc_x]
 mov cx, [dc_w]
 mov dx, cx
 shr dx, 1
 sub ax, dx
 mov bx, HZ
 add bx, [dc_dy]
 mov dx, [dc_h]
 cmp byte [obj_t+di], 1
 je .cone
 sub bx, dx
 mov si, C_CONC
 call fillrect
 mov dx, [dc_h]
 shr dx, 2
 jnz .q
 inc dx
.q:
 mov si, C_LGRAY
 call fillrect
 mov bx, HZ
 add bx, [dc_dy]
 sub bx, dx
 mov si, C_CONCD
 call fillrect
 jmp .out
.cone:
 cmp word [dc_h], 8
 jae .cone2
 shr dx, 1
 jnz .ch
 inc dx
.ch:
 sub bx, dx
 mov si, C_CONE
 call fillrect
 mov si, cx
 shr si, 2
 add ax, si
 shr cx, 1
 jnz .cw
 inc cx
.cw:
 sub bx, dx
 mov si, C_CONE
 call fillrect
.out:
 popa
 ret
.cone2:
 mov cx, [dc_w]
 mov ax, cx
 shr ax, 1
 add cx, ax
 shr ax, 1
 mov dx, [dc_x]
 sub dx, ax
 mov ax, dx
 mov bx, HZ
 add bx, [dc_dy]
 mov dx, [dc_h]
 shr dx, 3
 jnz .sd
 inc dx
.sd:
 mov si, C_DGRAY
 call fillrect
 mov di, cone_b
 mov bp, 5
.cb:
 mov ax, [di]
 mul word [dc_h]
 shr ax, 3
 mov [tr_cy], ax
 mov ax, [di+2]
 mul word [dc_h]
 shr ax, 3
 sub ax, [tr_cy]
 jnz .hh
 mov ax, 1
.hh:
 mov [tr_h], ax
 mov ax, [di+4]
 mul word [dc_w]
 shr ax, 3
 jnz .ww
 mov ax, 1
.ww:
 mov cx, ax
 shr ax, 1
 mov dx, [dc_x]
 sub dx, ax
 mov ax, dx
 mov bx, HZ
 add bx, [dc_dy]
 sub bx, [tr_cy]
 sub bx, [tr_h]
 mov dx, [tr_h]
 mov si, [di+6]
 call fillrect
 mov dx, cx
 shr dx, 2
 jnz .dq
 inc dx
.dq:
 add ax, cx
 sub ax, dx
 mov cx, dx
 mov dx, [tr_h]
 mov si, [di+8]
 call fillrect
 add di, 10
 dec bp
 jnz .cb
 popa
 ret

pk_sensor_draw:            ; 8-segment bar + "SENSOR 0.8 m"
 call pk_sensor_calc
 mov ax, [pk_dist]
 xor dx, dx
 mov cx, 10
 div cx
 mov bx, 8
 sub bx, ax
 jns .n
 xor bx, bx
.n:
 xor di, di
.s:
 mov si, C_DGRAY
 cmp di, bx
 jae .col
 mov si, C_GREEN
 cmp di, 3
 jb .col
 mov si, C_YELLOW
 cmp di, 6
 jb .col
 mov si, C_RED
.col:
 mov ax, di
 mov dx, 10
 mul dx
 add ax, 8
 push bx
 mov bx, 18
 mov cx, 8
 mov dx, 7
 call fillrect
 pop bx
 inc di
 cmp di, 8
 jb .s
 SETTXT C_WHITE, 1
 mov ax, 8
 mov bx, 28
 mov si, txt_sensor
 call print_str
 mov ax, [pk_dist]
 cmp ax, 99
 jbe .d
 mov ax, 99
.d:
 xor dx, dx
 mov cx, 10
 div cx
 mov [pk_tenth], dx
 mov dx, ax
 mov ax, 64
 mov bx, 28
 call print_num_nz
 mov ax, [pn_endx]
 mov bx, 28
 mov dl, '.'
 call putc
 add ax, 8
 mov dl, [pk_tenth]
 add dl, '0'
 call putc
 add ax, 8
 mov si, txt_m
 call print_str
 ret

pk_banner:                 ; dark rounded box with the level name
 mov si, C_LGRAY
 mov ax, 90
 mov bx, 40
 mov cx, 140
 mov dx, 16
 call fillrect
 mov ax, 88
 mov bx, 42
 mov cx, 144
 mov dx, 12
 call fillrect
 mov si, C_BLACK
 mov ax, 91
 mov bx, 41
 mov cx, 138
 mov dx, 14
 call fillrect
 mov ax, 89
 mov bx, 43
 mov cx, 142
 mov dx, 10
 call fillrect
 SETTXT C_WHITE, 1
 mov ax, 96
 mov bx, 44
 mov si, txt_banner
 call print_str
 ret

; menu.asm - start menu, message box, parking stub
run_menu:
 call clear_kp
 mov word [camx], 0
.f:
 mov es, [bufseg]
 add word [pos], 3
 mov word [maxdy], 135
 call draw_sky
 call hw_draw_rows
 mov ax, 40
 mov bx, 52
 mov cx, 240
 mov dx, 126
 mov si, C_WHITE
 call fillrect
 mov ax, 42
 mov bx, 54
 mov cx, 236
 mov dx, 122
 mov si, C_DASH
 call fillrect
 SETTXT C_BLACK, 2
 mov ax, 33
 mov bx, 15
 mov si, txt_title
 call print_str
 SETTXT C_ORANGE, 2
 mov ax, 32
 mov bx, 14
 call print_str
 SETTXT C_WHITE, 1
 mov ax, 56
 mov bx, 66
 mov si, txt_m1
 call print_str
 mov bx, 82
 mov si, txt_m2
 call print_str
 mov bx, 98
 mov si, txt_mv
 call print_str
 mov si, txt_fpp
 cmp byte [view], 0
 je .v
 mov si, txt_tpp
.v:
 mov ax, 152
 call print_str
 mov ax, 56
 mov bx, 114
 mov si, txt_mh
 call print_str
 mov si, txt_lite
 cmp byte [hudmode], 0
 je .hh
 mov si, txt_orig
.hh:
 mov ax, 152
 call print_str
 mov ax, 56
 mov bx, 130
 mov si, txt_mq
 call print_str
 mov ax, 56
 mov bx, 156
 mov si, txt_hint
 call print_str
 call flip
 cmp byte [kpress+K_1], 0
 jne .r1
 cmp byte [kpress+K_2], 0
 jne .r2
 cmp byte [kpress+K_ESC], 0
 jne .rq
 cmp byte [kpress+K_V], 0
 je .nv
 mov byte [kpress+K_V], 0
 xor byte [view], 1
.nv:
 cmp byte [kpress+K_H], 0
 je .nh
 mov byte [kpress+K_H], 0
 xor byte [hudmode], 1
.nh:
 jmp .f
.r1:
 mov byte [kpress+K_1], 0
 mov al, 1
 ret
.r2:
 mov byte [kpress+K_2], 0
 mov al, 2
 ret
.rq:
 mov byte [kpress+K_ESC], 0
 xor al, al
 ret

msgbox:                    ; SI=title (scale 2) DI=subtitle or 0 ; waits ENTER/ESC
 mov es, [bufseg]
 push si
 push di
 mov ax, 50
 mov bx, 70
 mov cx, 220
 mov dx, 84
 mov si, C_WHITE
 call fillrect
 mov ax, 52
 mov bx, 72
 mov cx, 216
 mov dx, 80
 mov si, C_DASH
 call fillrect
 pop di
 pop si
 SETTXT C_YELLOW, 2
 mov ax, 64
 mov bx, 80
 call print_str
 SETTXT C_WHITE, 1
 or di, di
 jz .ns
 mov si, di
 mov ax, 64
 mov bx, 104
 call print_str
.ns:
 cmp byte [mb_score], 0
 je .nsc
 SETTXT C_YELLOW, 1
 mov si, txt_score
 mov ax, 64
 mov bx, 118
 call print_str
 mov dx, [score]
 mov ax, 112
 mov bx, 118
 call print_num_nz
.nsc:
 SETTXT C_WHITE, 1
 mov si, txt_enter
 mov ax, 64
 mov bx, 136
 call print_str
 call clear_kp
.w:
 call flip
 cmp byte [kpress+K_ENTER], 0
 jne .d
 cmp byte [kpress+K_ESC], 0
 je .w
.d:
 mov byte [kpress+K_ENTER], 0
 mov byte [kpress+K_ESC], 0
 ret

start:
 cld
 call init_tables
 call init_video
 call build_sky
 call hook_kb
.menu:
 call run_menu
 cmp al, 1
 je .hw
 cmp al, 2
 je .pk
 jmp quit
.hw:
 call highway_run
 jmp .menu
.pk:
 call parking_run
 jmp .menu

quit:
 call unhook_kb
 call shutdown_video
 mov ax, 0x4c00
 int 0x21
