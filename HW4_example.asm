[org 0x7c00]				; Assembly command
						; Let NASM compiler know starting address of memory
						; BIOS reads 1st sector and copied it on memory address 0x7c00
[bits 16] 				; Assembly command
						; Let NASM compiler know that this code consists of 16bits

[SECTION .text] 		; text section

START:					; boot loader(1st sector) starts

    	cli

    	xor ax, ax
    	mov ds, ax
    	mov ss, ax
    	mov sp, 0x9000 		; stack pointer 0x9000
    	mov ax, 0xB800
    	mov es, ax 			; memory address of printing on screen

    	sti

    call load_sectors 		; load rest sectors

    jmp sector_2

load_sectors:			 	; read and copy the rest sectors of disk

   	push es
    xor ax, ax
    mov es, ax								; es=0x0000
 	mov bx, sector_2 					; es:bx, Buffer Address Pointer
    mov ah,2 								; Read Sector Mode
    mov al,(sector_end - sector_2)/512 + 1  	; Sectors to Read Count
    mov ch,0 								; Cylinder Number=0
    mov cl,2 								; Sector Number=2
    mov dh,0 								; Head=0
    mov dl,0 								; Drive=0, A:drive
	int 0x13 								; BIOS interrupt
											; Services depend on ah value
    pop es
    ret

times   510-($-$$) db 0 		; $ : current address, $$ : start address of SECTION
								; $-$$ means the size of source
dw      0xAA55 				; signature bytes
								; End of Master Boot Record(1st Sector)
							
sector_2:					; Program Starts
	cli		
	lgdt	[gdt_ptr]			; Load GDT	
	
	mov eax, cr0
	or eax, 0x00000001
	mov cr0, eax		; Switch Real mode to Protected mode	
	
	jmp SYS_CODE_SEL:Protected_START	; jump Protected_START
										; Remove prefetch queue
Protected_START:
[bits 32]
; this task could say "Task0"

	mov ax, SYS_DATA_SEL
	mov ds, ax
	mov ss, ax
	mov fs, ax
	mov gs, ax
	mov es, ax
	mov esp, 0xA000
	
	mov ax, Video_SEL
	mov es, ax	
	mov eax, MSG_Protected_MODE_Test
	mov edi, 80*2*1+2*0
	mov bl, 0x02
	call printf
	
	mov eax, Busy_Flag
	mov edi, 80*2*9+2*0
	mov bl, 0x02
	call printf	

	mov eax, Registers
	mov edi, 80*2*17+2*0
	mov bl, 0x02
	call printf
	
	mov eax, TSS
	mov edi, 80*2*14+2*50
	mov bl, 0x02
	call printf		
	
	call print_busy1_init
	call print_busy2_init
	call print_busy3_init

;------------------------------------------------------------------------------------	
; Base of TSS descriptors and LDTR descriptors									;
; Initialize three TSS fields														;
; Jump to Task1																		;
;																					;
;------------------------------------------------------------------------------------	

	; --- LDT base address를 각 LDTR GDT descriptor에 기록 ---
	mov eax, ldt1
	mov word [gdt7+2], ax
	shr eax, 16
	mov byte [gdt7+4], al
	mov byte [gdt7+7], ah

	mov eax, ldt2
	mov word [gdt8+2], ax
	shr eax, 16
	mov byte [gdt8+4], al
	mov byte [gdt8+7], ah

	mov eax, ldt3
	mov word [gdt9+2], ax
	shr eax, 16
	mov byte [gdt9+4], al
	mov byte [gdt9+7], ah

	; --- TSS base address를 각 TSS GDT descriptor에 기록 ---
	mov eax, tss1
	mov word [gdt4+2], ax
	shr eax, 16
	mov byte [gdt4+4], al
	mov byte [gdt4+7], ah

	mov eax, tss2
	mov word [gdt5+2], ax
	shr eax, 16
	mov byte [gdt5+4], al
	mov byte [gdt5+7], ah

	mov eax, tss3
	mov word [gdt6+2], ax
	shr eax, 16
	mov byte [gdt6+4], al
	mov byte [gdt6+7], ah

	; --- TSS0 base address를 GDT descriptor에 기록 (Task0 초기 TR용) ---
	mov eax, tss0
	mov word [gdt11+2], ax
	shr eax, 16
	mov byte [gdt11+4], al
	mov byte [gdt11+7], ah

	; --- TSS1 초기화 ---
	mov dword [tss1+32],  Task1          ; EIP
	mov dword [tss1+36],  0x00000002     ; EFLAGS
	mov dword [tss1+56],  0xA000         ; ESP
	mov word  [tss1+72],  Video_SEL      ; ES
	mov word  [tss1+76],  LDT_CODE_SEL1  ; CS
	mov word  [tss1+80],  LDT_DATA_SEL1  ; SS
	mov word  [tss1+84],  LDT_DATA_SEL1  ; DS
	mov word  [tss1+96],  LDTR1          ; LDT Segment Selector

	; --- TSS2 초기화 ---
	mov dword [tss2+32],  Task2          ; EIP
	mov dword [tss2+36],  0x00000002     ; EFLAGS
	mov dword [tss2+56],  0xB000         ; ESP
	mov word  [tss2+72],  Video_SEL      ; ES
	mov word  [tss2+76],  LDT_CODE_SEL2  ; CS
	mov word  [tss2+80],  LDT_DATA_SEL2  ; SS
	mov word  [tss2+84],  LDT_DATA_SEL2  ; DS
	mov word  [tss2+96],  LDTR2          ; LDT Segment Selector

	; --- TSS3 초기화 ---
	mov dword [tss3+32],  Task3            ; EIP
	mov dword [tss3+36],  0x00000002       ; EFLAGS
	mov dword [tss3+56],  0xC000           ; ESP
	mov word  [tss3+72],  Video_SEL        ; ES
	mov word  [tss3+76],  LDT_CODE_SEL3_0  ; CS
	mov word  [tss3+80],  LDT_DATA_SEL3    ; SS
	mov word  [tss3+84],  LDT_DATA_SEL3    ; DS
	mov word  [tss3+96],  LDTR3            ; LDT Segment Selector

	; --- TR에 TSS0 로드 (Task0의 현재 TSS로 설정) ---
	; Task Register를 초기화하지 않으면 jmp TSS1_SEL:0 실행 시
	; 프로세서가 현재 태스크 상태를 저장할 TSS를 알 수 없어 #GP Fault 발생
	mov ax, TSS0_SEL
	ltr ax

	; --- Task0 → Task1: JMP via TSS1 selector (task switch) ---
	jmp TSS1_SEL:0

Task1:
	call print_busy1_task
	call print_reg_1

	; print "Task Switching Start"
	mov eax, Task1_Start
	mov edi, 80*2*2+2*0
	mov bl, 0x02
	call printf

	mov eax, 0x0A
	mov ebx, 0x0B
	cmp eax, ebx

	; Task1 → Task2: CALL via TSS2 selector (task switch)
	call TSS2_SEL:0

	; print "Task1 switched BACK from Task2"
	mov eax, Task1_Back
	mov edi, 80*2*7+2*0
	mov bl, 0x02
	call printf
	
	call print_tss1_store
	call print_tss2_store
	call print_tss3_store
	call print_busy1_end
	call print_busy2_end
	call print_busy3_end
	
	jmp $					; ending point
						; when switched back from task2, this line must be active to end program
	
	
	
Task2:

	call print_reg_2
	call print_busy2_task
	
	; print "Task2 switched from Task1"
	mov eax, Task2_Start
	mov edi, 80*2*3+2*0
	mov bl, 0x02
	call printf
	
	mov eax, 0x0A
	push eax
	mov ebx, 0x0B
	push ebx
	mov ecx, 0x0C
	push ecx

	; Task2 → Task3: CALL via Task Gate descriptor (task switch)
	call Task_Gate_SEL:0

	; print "Task2 switched BACK from Task3"
	mov eax, Task2_Back
	mov edi, 80*2*6+2*0
	mov bl, 0x02
	call printf

	; Task2 → Task1: IRET (NT flag에 의한 task switch, back link = TSS1_SEL)
	iret

Task3:

	call print_reg_3
	call print_busy3_task
	
	; print "Task3 switched from Task2"
	mov eax, Task3_Start
	mov edi, 80*2*4+2*0
	mov bl, 0x02
	call printf
	
	; Task3 → Task3_Next: far jump via LDT_CODE_SEL3_1 (task switch 아님, CS 변경만)
	jmp LDT_CODE_SEL3_1:Task3_next
	
Task3_next:

	; print "Jumped to Task3_Next with LDT_CODE_SEL3_1"
	mov eax, MSG_TASK3_Next
	mov edi, 80*2*5+2*0
	mov bl, 0x02
	call printf

	; Task3_Next → Task2: IRET (NT flag에 의한 task switch, back link = TSS2_SEL)
	iret

	jmp $		; safety halt (실제로는 도달하지 않음)
			
;------------------------------------------------------------------------------------------

	
;------------------------------------------------------------------------------------------

MSG_Protected_MODE_Test: db'Protected Mode',0
Task1_Start: db'Task Switching Start',0
Task2_Start: db'Task2 switched from Task1',0
Task3_Start: db'Task3 switched from Task2',0
Task2_Back: db'Task2 switched BACK from Task3',0
Task1_Back: db'Task1 switched BACK from Task2',0
Busy_Flag: db'***** Busy Flag *****',0
Registers: db'*** ESP, CS, DS, EFLAGS ***',0
TSS: db'*** TSS1, TSS2, TSS3 ***',0
MSG_TASK3_Next: db'Jumped to Task3_Next with LDT_CODE_SEL3_1',0
temp: dd 0

printf:
	mov cl, byte [ds:eax]
	mov byte [es: edi], cl
	inc edi
	mov byte [es: edi], bl
	inc edi

	inc eax							
	mov cl, byte [ds:eax]
	mov ch, 0
	cmp cl, ch		
	je printf_end				
	jmp printf	

printf_end:
	ret
	
printf1:
	inc eax
	inc eax
	inc eax
	mov bh, 0x01
	jmp printf2
printf2:
	mov cl, byte [ds:eax]
	
	mov dl, cl
	shr dl, 4
	cmp dl, 0x09
	ja a1
	jmp a2
printf3:
	mov byte [es: edi], dl
	inc edi
	mov byte [es: edi], bl
	inc edi
	mov dl, cl
	and dl, 0x0f
	cmp dl, 0x09
	ja a3
	jmp a4
printf4:
	mov byte [es: edi], dl
	inc edi
	mov byte [es: edi], bl
	inc edi
	
	cmp bh, 0x04
	je printf_end1
	jmp a5

a1 :
	add dl, 0x37
	jmp printf3	
a2 :
	add dl, 0x30
	jmp printf3
a3 :
	add dl, 0x37
	jmp printf4
a4 :
	add dl, 0x30
	jmp printf4
a5 :
	add bh, 0x01
	dec eax
	jmp printf2
printf_end1:
	ret


	
;--------------------------------------------------------------------------------------------

print_busy1_init:
	pushad
	pushfd
	mov eax, [gdt4+4]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*10+0					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
print_busy2_init:
	pushad
	pushfd
	mov eax, [gdt5+4]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*11+0					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret		
print_busy3_init:
	pushad
	pushfd
	mov eax, [gdt6+4]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*12+0					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
	
print_busy1_task:
	pushad
	pushfd
	mov eax, [gdt4+4]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*10+2*10					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
print_busy2_task:
	pushad
	pushfd
	mov eax, [gdt5+4]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*11+2*10					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret		
print_busy3_task:
	pushad
	pushfd
	mov eax, [gdt6+4]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*12+2*10					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
	
print_busy1_end:
	pushad
	pushfd
	mov eax, [gdt4+4]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*10+2*20					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
print_busy2_end:
	pushad
	pushfd
	mov eax, [gdt5+4]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*11+2*20					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret		
print_busy3_end:
	pushad
	pushfd
	mov eax, [gdt6+4]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*12+2*20					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
;--------------------------------------------------------------------------------	

print_reg_esp_1:
	pushad
	pushfd
	mov eax, esp
	add eax, 0x28
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*18+2*0					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
print_reg_cs_1:
	pushad
	pushfd
	mov [temp], cs
	mov eax, temp
	mov edi, 80*2*19+2*0					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	

print_reg_ds_1:
	pushad
	pushfd
	mov [temp], ds
	mov eax, temp
	mov edi, 80*2*20+2*0					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
	
print_reg_eflags_1:
	pushad
	pushfd
	mov eax, [esp]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*21+2*0					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
print_reg_1:
	call print_reg_esp_1
	call print_reg_cs_1
	call print_reg_ds_1
	call print_reg_eflags_1
	ret
	
print_reg_esp_2:
	pushad
	pushfd
	mov eax, esp
	add eax, 0x28
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*18+2*10					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
print_reg_cs_2:
	pushad
	pushfd
	mov [temp], cs
	mov eax, temp
	mov edi, 80*2*19+2*10					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	

print_reg_ds_2:
	pushad
	pushfd
	mov [temp], ds
	mov eax, temp
	mov edi, 80*2*20+2*10					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
	
print_reg_eflags_2:
	pushad
	pushfd
	mov eax, [esp]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*21+2*10					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
print_reg_2:
	call print_reg_esp_2
	call print_reg_cs_2
	call print_reg_ds_2
	call print_reg_eflags_2
	ret
	
print_reg_esp_3:
	pushad
	pushfd
	mov eax, esp
	add eax, 0x28
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*18+2*20					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
print_reg_cs_3:
	pushad
	pushfd
	mov [temp], cs
	mov eax, temp
	mov edi, 80*2*19+2*20					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	

print_reg_ds_3:
	pushad
	pushfd
	mov [temp], ds
	mov eax, temp
	mov edi, 80*2*20+2*20					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
	
print_reg_eflags_3:
	pushad
	pushfd
	mov eax, [esp]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*21+2*20					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
print_reg_3:
	call print_reg_esp_3
	call print_reg_cs_3
	call print_reg_ds_3
	call print_reg_eflags_3
	ret
	
;----------------------------------------------------------------------------------------

print_tss1_store:
	pushad
	pushfd
	mov eax, [tss1+96]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*15+2*50					
	mov bl, 0x02
	call printf1

	
	mov eax, [tss1+84]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*16+2*50					
	mov bl, 0x02
	call printf1
	
	mov eax, [tss1+76]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*17+2*50					
	mov bl, 0x02
	call printf1
	
	mov eax, [tss1+72]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*18+2*50					
	mov bl, 0x02
	call printf1
		
	mov eax, [tss1+56]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*19+2*50					
	mov bl, 0x02
	call printf1
		
	mov eax, [tss1+36]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*20+2*50					
	mov bl, 0x02
	call printf1
	
	mov eax, [tss1+32]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*21+2*50					
	mov bl, 0x02
	call printf1
	
	mov eax, [tss1]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*22+2*50					
	mov bl, 0x02
	call printf1
	
	popfd
	popad
	ret
	
	
print_tss2_store:
	pushad
	pushfd
	mov eax, [tss2+96]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*15+2*60					
	mov bl, 0x02
	call printf1

	
	mov eax, [tss2+84]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*16+2*60					
	mov bl, 0x02
	call printf1
	
	mov eax, [tss2+76]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*17+2*60					
	mov bl, 0x02
	call printf1
	
	mov eax, [tss2+72]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*18+2*60					
	mov bl, 0x02
	call printf1
		
	mov eax, [tss2+56]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*19+2*60					
	mov bl, 0x02
	call printf1
		
	mov eax, [tss2+36]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*20+2*60					
	mov bl, 0x02
	call printf1
	
	mov eax, [tss2+32]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*21+2*60					
	mov bl, 0x02
	call printf1
	
	mov eax, [tss2]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*22+2*60					
	mov bl, 0x02
	call printf1
	
	popfd
	popad
	ret
	
	
print_tss3_store:
	pushad
	pushfd
	mov eax, [tss3+96]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*15+2*70					
	mov bl, 0x02
	call printf1

	
	mov eax, [tss3+84]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*16+2*70					
	mov bl, 0x02
	call printf1
	
	mov eax, [tss3+76]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*17+2*70					
	mov bl, 0x02
	call printf1
	
	mov eax, [tss3+72]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*18+2*70					
	mov bl, 0x02
	call printf1
		
	mov eax, [tss3+56]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*19+2*70					
	mov bl, 0x02
	call printf1
		
	mov eax, [tss3+36]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*20+2*70					
	mov bl, 0x02
	call printf1
	
	mov eax, [tss3+32]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*21+2*70					
	mov bl, 0x02
	call printf1
	
	mov eax, [tss3]
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*22+2*70					
	mov bl, 0x02
	call printf1
	
	popfd
	popad
	ret
;--------------------------------------------------------------------------------	

print_register:
	pushad
	pushfd
	mov [temp], eax
	mov eax, temp
	mov edi, 80*2*1+2*60					
	mov bl, 0x02
	call printf1
	popfd
	popad
	ret	
	
;----------------------------------tss-----------------------------------
; Make 3 TSS field (+ TSS0 for Task Register initialization)           ;
;------------------------------------------------------------------------

; TSS0: Task0 전용 더미 TSS (ltr ax 용도만 사용, Task0 상태 저장에 쓰임)
tss0:
	times 104 db 0

tss1:
	times 104 db 0

tss2:
	times 104 db 0

tss3:
	times 104 db 0

;-------------------------Global Descriptor Table------------------------
;null descriptor. gdt_ptr could be put here to save a few
gdt:
	dw	0			; limit 15:0
	dw	0			; base 15:0
	db	0			; base 23:16
	db	0			; type
	db	0			; limit 19:16, flags
	db	0			; base 31:24
;Code Segment Descriptor
SYS_CODE_SEL equ	08h
gdt1:
	dw	0FFFFh		; limit 15:0
	dw	00000h		; base 15:0					
	db	0			; base 23:16
	db	9Ah			; present, ring 0, code, non-conforming, readable
	db	0cfh		; limit 19:16, flags
	db	0			; base 31:24
;Data Segment Descriptor
SYS_DATA_SEL equ	10h
gdt2:
	dw	0FFFFh		; limit 15:0
	dw	00000h		; base 23:16				
	db	0			; base 23:16
	db	92h			; present, ring 0, data, expand-up, writable
	db	0cfh		; limit 19:16, flags
	db	0			; base 31:24
;Video Segment Descriptor
Video_SEL	equ	18h				
gdt3:
	dw	0FFFFh		; limit 15:0
	dw	08000h		; base 23:16				
	db	0Bh			; base 23:16
	db	92h			; present, ring 0, data, expand-up, writable
	db	40h			; limit 19:16, flags
	db	00h			; base 31:24
;-------------------------------------------------------------------------
; TSS selector for three Task                                            ;
; LDTR descriptors for three LDTs                                        ;
; Task Gate Descriptor for TSS3 selector                                 ;
; TSS0 Descriptor for initial Task Register (ltr)                        ;
;-------------------------------------------------------------------------

TSS1_SEL equ 20h
gdt4:
	dw	0068h
	dw	0000h
	db	00h
	db	89h			; P=1, DPL=0, S=0, Type=1001 (32-bit TSS Available)
	db	00h
	db	00h

TSS2_SEL equ 28h
gdt5:
	dw	0068h
	dw	0000h
	db	00h
	db	89h
	db	00h
	db	00h

TSS3_SEL equ 30h
gdt6:
	dw	0068h
	dw	0000h
	db	00h
	db	89h
	db	00h
	db	00h

LDTR1 equ 38h
gdt7:
	dw	000Fh		; [FIX] LDT1은 2개 entry(16 bytes) → limit = 0x000F
	dw	0000h
	db	00h
	db	82h			; P=1, DPL=0, S=0, Type=0010 (LDT)
	db	00h
	db	00h

LDTR2 equ 40h
gdt8:
	dw	0017h		; LDT2는 3개 entry(24 bytes) → limit = 0x0017
	dw	0000h
	db	00h
	db	82h
	db	00h
	db	00h

LDTR3 equ 48h
gdt9:
	dw	001Fh		; LDT3는 4개 entry(32 bytes) → limit = 0x001F
	dw	0000h
	db	00h
	db	82h
	db	00h
	db	00h

Task_Gate_SEL equ 50h
gdt10:
	dw	0000h		; Reserved
	dw	TSS3_SEL	; TSS Segment Selector (→ TSS3)
	db	00h			; Reserved
	db	85h			; P=1, DPL=0, S=0, Type=0101 (Task Gate)
	dw	0000h		; Reserved

; TSS0 Descriptor: Task0의 TR 초기화용 더미 TSS
; ltr ax 실행 시 Task0의 현재 TSS로 등록됨 (jmp TSS1_SEL:0 시 이곳에 Task0 상태 저장)
TSS0_SEL equ 58h
gdt11:
	dw	0068h		; limit = 0x68 (104 bytes)
	dw	0000h		; base[15:0] (런타임에 tss0 주소로 채워짐)
	db	00h			; base[23:16]
	db	89h			; P=1, DPL=0, S=0, Type=1001 (32-bit TSS Available)
	db	00h
	db	00h

gdt_end:

gdt_ptr:
	dw	gdt_end - gdt - 1	; GDT limit
	dd	gdt				; linear addr of GDT (set above)
	
;-------------------------Local Descriptor Table-------------------------
; Make Local Descriptor Tables.                                         ;
; Fill Code Segment Descriptors and Data Segment Descriptors            ;
;-------------------------------------------------------------------------

ldt1:
LDT_DATA_SEL1 equ 04h		; index=0, TI=1, RPL=0
ldt10:
	dw	0FFFFh
	dw	0000h
	db	0
	db	92h			; Data: expand-up, read/write, not accessed
	db	0CFh
	db	00h

LDT_CODE_SEL1 equ 0Ch		; index=1, TI=1, RPL=0
ldt11:
	dw	0FFFFh
	dw	0000h
	db	0
	db	9Ah			; Code: non-conforming, execute/read, not accessed
	db	0CFh
	db	00h

ldt2:
LDT_DATA_SEL2 equ 04h		; index=0, TI=1, RPL=0
ldt20:
	dw	0FFFFh
	dw	0000h
	db	0
	db	92h
	db	0CFh
	db	00h

; NULL0 (index=1)
ldt21:
	dw	0
	dw	0
	db	0
	db	0
	db	0
	db	0

LDT_CODE_SEL2 equ 14h		; index=2, TI=1, RPL=0
ldt22:
	dw	0FFFFh
	dw	0000h
	db	0
	db	9Ah
	db	0CFh
	db	00h

ldt3:
LDT_DATA_SEL3 equ 04h		; index=0, TI=1, RPL=0
ldt30:
	dw	0FFFFh
	dw	0000h
	db	0
	db	92h
	db	0CFh
	db	00h

LDT_CODE_SEL3_0 equ 0Ch	; index=1, TI=1, RPL=0
ldt31:
	dw	0FFFFh
	dw	0000h
	db	0
	db	9Ah
	db	0CFh
	db	00h

; NULL1 (index=2)
ldt32:
	dw	0
	dw	0
	db	0
	db	0
	db	0
	db	0

LDT_CODE_SEL3_1 equ 1Ch	; index=3, TI=1, RPL=0
ldt33:
	dw	0FFFFh
	dw	0000h
	db	0
	db	9Ah
	db	0CFh
	db	00h

sector_end:
