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
