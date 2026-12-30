; Inlineable bare-metal RAM, port I/O & math primitives for LLVM -Oz IPO over Blood 0.0.28 IR.
target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-linux-gnu"

define available_externally zeroext i8 @hal_r8(i64 %a) alwaysinline nounwind willreturn {
  %p = inttoptr i64 %a to ptr
  %v = load i8, ptr %p, align 1
  ret i8 %v
}

define available_externally void @hal_w8(i64 %a, i8 zeroext %v) alwaysinline nounwind willreturn {
  %p = inttoptr i64 %a to ptr
  store i8 %v, ptr %p, align 1
  ret void
}

define available_externally i32 @hal_r32(i64 %a) alwaysinline nounwind willreturn {
  %p = inttoptr i64 %a to ptr
  %v = load i32, ptr %p, align 1
  ret i32 %v
}

define available_externally void @hal_w32(i64 %a, i32 %v) alwaysinline nounwind willreturn {
  %p = inttoptr i64 %a to ptr
  store i32 %v, ptr %p, align 1
  ret void
}

define available_externally i64 @hal_r64(i64 %a) alwaysinline nounwind willreturn {
  %p = inttoptr i64 %a to ptr
  %v = load i64, ptr %p, align 1
  ret i64 %v
}

define available_externally void @hal_w64(i64 %a, i64 %v) alwaysinline nounwind willreturn {
  %p = inttoptr i64 %a to ptr
  store i64 %v, ptr %p, align 1
  ret void
}

define available_externally zeroext i8 @hal_font_row(i8 zeroext %ch, i8 zeroext %row) alwaysinline nounwind willreturn {
  %c64 = zext i8 %ch to i64
  %sh = shl nuw nsw i64 %c64, 4
  %r64 = zext i8 %row to i64
  %off = or i64 %sh, %r64
  %addr = add nuw nsw i64 %off, 24576
  %p = inttoptr i64 %addr to ptr
  %v = load i8, ptr %p, align 1
  ret i8 %v
}

define available_externally zeroext i8 @hal_inb(i16 zeroext %port) alwaysinline nounwind {
  %v = call i8 asm sideeffect "inb $1, $0", "={al},N{dx},~{dirflag},~{fpsr},~{flags}"(i16 %port)
  ret i8 %v
}

define available_externally void @hal_outb(i16 zeroext %port, i8 zeroext %v) alwaysinline nounwind {
  call void asm sideeffect "outb $0, $1", "{al},N{dx},~{dirflag},~{fpsr},~{flags}"(i8 %v, i16 %port)
  ret void
}

define available_externally zeroext i16 @hal_inw(i16 zeroext %port) alwaysinline nounwind {
  %v = call i16 asm sideeffect "inw $1, $0", "={ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i16 %port)
  ret i16 %v
}

define available_externally void @hal_outw(i16 zeroext %port, i16 zeroext %v) alwaysinline nounwind {
  call void asm sideeffect "outw $0, $1", "{ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i16 %v, i16 %port)
  ret void
}

define available_externally i32 @hal_inl(i16 zeroext %port) alwaysinline nounwind {
  %v = call i32 asm sideeffect "inl $1, $0", "={eax},N{dx},~{dirflag},~{fpsr},~{flags}"(i16 %port)
  ret i32 %v
}

define available_externally void @hal_outl(i16 zeroext %port, i32 %v) alwaysinline nounwind {
  call void asm sideeffect "outl $0, $1", "{eax},N{dx},~{dirflag},~{fpsr},~{flags}"(i32 %v, i16 %port)
  ret void
}

define available_externally void @hal_pause() alwaysinline nounwind {
  call void asm sideeffect "pause", "~{memory},~{dirflag},~{fpsr},~{flags}"()
  ret void
}

define available_externally void @hal_hlt_wait() alwaysinline nounwind {
  call void asm sideeffect "sti; hlt", "~{memory},~{dirflag},~{fpsr},~{flags}"()
  ret void
}

define available_externally zeroext i8 @hal_vr8(i64 %a) alwaysinline nounwind {
  %p = inttoptr i64 %a to ptr
  %v = load volatile i8, ptr %p, align 1
  ret i8 %v
}

define available_externally i32 @hal_vr32(i64 %a) alwaysinline nounwind {
  %p = inttoptr i64 %a to ptr
  %v = load volatile i32, ptr %p, align 1
  ret i32 %v
}

define available_externally void @hal_vw32(i64 %a, i32 %v) alwaysinline nounwind {
  %p = inttoptr i64 %a to ptr
  store volatile i32 %v, ptr %p, align 1
  ret void
}

define available_externally i64 @hal_vr64(i64 %a) alwaysinline nounwind {
  %p = inttoptr i64 %a to ptr
  %v = load volatile i64, ptr %p, align 1
  ret i64 %v
}

define available_externally void @hal_vw64(i64 %a, i64 %v) alwaysinline nounwind {
  %p = inttoptr i64 %a to ptr
  store volatile i64 %v, ptr %p, align 1
  ret void
}

define available_externally i64 @hal_udiv(i64 %a, i64 %b) alwaysinline nounwind willreturn {
  %z = icmp eq i64 %b, 0
  br i1 %z, label %zero, label %ok
zero:
  ret i64 0
ok:
  %q = udiv i64 %a, %b
  ret i64 %q
}

define available_externally i64 @hal_umod(i64 %a, i64 %b) alwaysinline nounwind willreturn {
  %z = icmp eq i64 %b, 0
  br i1 %z, label %zero, label %ok
zero:
  ret i64 0
ok:
  %r = urem i64 %a, %b
  ret i64 %r
}

define available_externally i64 @hal_sdiv(i64 %a, i64 %b) alwaysinline nounwind willreturn {
  %z = icmp eq i64 %b, 0
  br i1 %z, label %zero, label %ok
zero:
  ret i64 0
ok:
  %q = sdiv i64 %a, %b
  ret i64 %q
}
