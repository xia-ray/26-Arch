
labtorture-test.elf:     file format elf64-littleriscv


Disassembly of section .text:

0000000080000000 <_start>:
    80000000:	0000a117          	auipc	sp,0xa
    80000004:	ae010113          	addi	sp,sp,-1312 # 80009ae0 <_stack_top>
    80000008:	00001297          	auipc	t0,0x1
    8000000c:	1c828293          	addi	t0,t0,456 # 800011d0 <_ZL5mem_a>
    80000010:	00002317          	auipc	t1,0x2
    80000014:	ac030313          	addi	t1,t1,-1344 # 80001ad0 <_ZL4sink>
    80000018:	0062d863          	bge	t0,t1,80000028 <end_clear_bss>

000000008000001c <clear_bss_loop>:
    8000001c:	0002b023          	sd	zero,0(t0)
    80000020:	00828293          	addi	t0,t0,8
    80000024:	fe62cce3          	blt	t0,t1,8000001c <clear_bss_loop>

0000000080000028 <end_clear_bss>:
    80000028:	179000ef          	jal	800009a0 <main>
    8000002c:	0005006b          	.word	0x0005006b

0000000080000030 <halt>:
    80000030:	0000006f          	j	80000030 <halt>

0000000080000034 <_Z5put_iIiEvT_>:
    80000034:	fb010113          	addi	sp,sp,-80
    80000038:	04813023          	sd	s0,64(sp)
    8000003c:	03213823          	sd	s2,48(sp)
    80000040:	03313423          	sd	s3,40(sp)
    80000044:	04113423          	sd	ra,72(sp)
    80000048:	02913c23          	sd	s1,56(sp)
    8000004c:	00050413          	mv	s0,a0
    80000050:	00810993          	addi	s3,sp,8
    80000054:	00000913          	li	s2,0
    80000058:	00a00593          	li	a1,10
    8000005c:	00040513          	mv	a0,s0
    80000060:	048010ef          	jal	800010a8 <__moddi3>
    80000064:	0305079b          	addiw	a5,a0,48
    80000068:	00f98023          	sb	a5,0(s3)
    8000006c:	00040513          	mv	a0,s0
    80000070:	00a00593          	li	a1,10
    80000074:	7b1000ef          	jal	80001024 <__divdi3>
    80000078:	0005041b          	sext.w	s0,a0
    8000007c:	00090493          	mv	s1,s2
    80000080:	00198993          	addi	s3,s3,1
    80000084:	0019091b          	addiw	s2,s2,1
    80000088:	fc0418e3          	bnez	s0,80000058 <_Z5put_iIiEvT_+0x24>
    8000008c:	40600637          	lui	a2,0x40600
    80000090:	00810793          	addi	a5,sp,8
    80000094:	009787b3          	add	a5,a5,s1
    80000098:	00710693          	addi	a3,sp,7
    8000009c:	00460613          	addi	a2,a2,4 # 40600004 <STACK_SIZE+0x405f8004>
    800000a0:	0007c703          	lbu	a4,0(a5)
    800000a4:	fff78793          	addi	a5,a5,-1
    800000a8:	00e60023          	sb	a4,0(a2)
    800000ac:	fed79ae3          	bne	a5,a3,800000a0 <_Z5put_iIiEvT_+0x6c>
    800000b0:	04813083          	ld	ra,72(sp)
    800000b4:	04013403          	ld	s0,64(sp)
    800000b8:	03813483          	ld	s1,56(sp)
    800000bc:	03013903          	ld	s2,48(sp)
    800000c0:	02813983          	ld	s3,40(sp)
    800000c4:	05010113          	addi	sp,sp,80
    800000c8:	00008067          	ret

00000000800000cc <_Z5put_iIxEvT_>:
    800000cc:	fb010113          	addi	sp,sp,-80
    800000d0:	04813023          	sd	s0,64(sp)
    800000d4:	04113423          	sd	ra,72(sp)
    800000d8:	02913c23          	sd	s1,56(sp)
    800000dc:	03213823          	sd	s2,48(sp)
    800000e0:	03313423          	sd	s3,40(sp)
    800000e4:	00050413          	mv	s0,a0
    800000e8:	00055a63          	bgez	a0,800000fc <_Z5put_iIxEvT_+0x30>
    800000ec:	406007b7          	lui	a5,0x40600
    800000f0:	02d00713          	li	a4,45
    800000f4:	00e78223          	sb	a4,4(a5) # 40600004 <STACK_SIZE+0x405f8004>
    800000f8:	40a00433          	neg	s0,a0
    800000fc:	00810993          	addi	s3,sp,8
    80000100:	00000913          	li	s2,0
    80000104:	00a00593          	li	a1,10
    80000108:	00040513          	mv	a0,s0
    8000010c:	79d000ef          	jal	800010a8 <__moddi3>
    80000110:	0305079b          	addiw	a5,a0,48
    80000114:	00f98023          	sb	a5,0(s3)
    80000118:	00040513          	mv	a0,s0
    8000011c:	00a00593          	li	a1,10
    80000120:	705000ef          	jal	80001024 <__divdi3>
    80000124:	00090493          	mv	s1,s2
    80000128:	00050413          	mv	s0,a0
    8000012c:	0019091b          	addiw	s2,s2,1
    80000130:	00198993          	addi	s3,s3,1
    80000134:	fc0518e3          	bnez	a0,80000104 <_Z5put_iIxEvT_+0x38>
    80000138:	40600637          	lui	a2,0x40600
    8000013c:	00810793          	addi	a5,sp,8
    80000140:	009787b3          	add	a5,a5,s1
    80000144:	00710693          	addi	a3,sp,7
    80000148:	00460613          	addi	a2,a2,4 # 40600004 <STACK_SIZE+0x405f8004>
    8000014c:	0007c703          	lbu	a4,0(a5)
    80000150:	fff78793          	addi	a5,a5,-1
    80000154:	00e60023          	sb	a4,0(a2)
    80000158:	fed79ae3          	bne	a5,a3,8000014c <_Z5put_iIxEvT_+0x80>
    8000015c:	04813083          	ld	ra,72(sp)
    80000160:	04013403          	ld	s0,64(sp)
    80000164:	03813483          	ld	s1,56(sp)
    80000168:	03013903          	ld	s2,48(sp)
    8000016c:	02813983          	ld	s3,40(sp)
    80000170:	05010113          	addi	sp,sp,80
    80000174:	00008067          	ret

0000000080000178 <_ZL10expect_u64yyi.part.0>:
    80000178:	fe010113          	addi	sp,sp,-32
    8000017c:	406006b7          	lui	a3,0x40600
    80000180:	00813823          	sd	s0,16(sp)
    80000184:	00913423          	sd	s1,8(sp)
    80000188:	01213023          	sd	s2,0(sp)
    8000018c:	00113c23          	sd	ra,24(sp)
    80000190:	00050913          	mv	s2,a0
    80000194:	00058493          	mv	s1,a1
    80000198:	00060413          	mv	s0,a2
    8000019c:	04600713          	li	a4,70
    800001a0:	00001797          	auipc	a5,0x1
    800001a4:	f5078793          	addi	a5,a5,-176 # 800010f0 <__moddi3+0x48>
    800001a8:	00468693          	addi	a3,a3,4 # 40600004 <STACK_SIZE+0x405f8004>
    800001ac:	00178793          	addi	a5,a5,1
    800001b0:	00e68023          	sb	a4,0(a3)
    800001b4:	0007c703          	lbu	a4,0(a5)
    800001b8:	fe071ae3          	bnez	a4,800001ac <_ZL10expect_u64yyi.part.0+0x34>
    800001bc:	00040513          	mv	a0,s0
    800001c0:	e75ff0ef          	jal	80000034 <_Z5put_iIiEvT_>
    800001c4:	406006b7          	lui	a3,0x40600
    800001c8:	02000713          	li	a4,32
    800001cc:	00001797          	auipc	a5,0x1
    800001d0:	f3478793          	addi	a5,a5,-204 # 80001100 <__moddi3+0x58>
    800001d4:	00468693          	addi	a3,a3,4 # 40600004 <STACK_SIZE+0x405f8004>
    800001d8:	00178793          	addi	a5,a5,1
    800001dc:	00e68023          	sb	a4,0(a3)
    800001e0:	0007c703          	lbu	a4,0(a5)
    800001e4:	fe071ae3          	bnez	a4,800001d8 <_ZL10expect_u64yyi.part.0+0x60>
    800001e8:	00090513          	mv	a0,s2
    800001ec:	ee1ff0ef          	jal	800000cc <_Z5put_iIxEvT_>
    800001f0:	40600937          	lui	s2,0x40600
    800001f4:	02000713          	li	a4,32
    800001f8:	00001797          	auipc	a5,0x1
    800001fc:	f1078793          	addi	a5,a5,-240 # 80001108 <__moddi3+0x60>
    80000200:	00490913          	addi	s2,s2,4 # 40600004 <STACK_SIZE+0x405f8004>
    80000204:	00178793          	addi	a5,a5,1
    80000208:	00e90023          	sb	a4,0(s2)
    8000020c:	0007c703          	lbu	a4,0(a5)
    80000210:	fe071ae3          	bnez	a4,80000204 <_ZL10expect_u64yyi.part.0+0x8c>
    80000214:	00048513          	mv	a0,s1
    80000218:	eb5ff0ef          	jal	800000cc <_Z5put_iIxEvT_>
    8000021c:	00a00793          	li	a5,10
    80000220:	406004b7          	lui	s1,0x40600
    80000224:	00f90023          	sb	a5,0(s2)
    80000228:	04600713          	li	a4,70
    8000022c:	00001797          	auipc	a5,0x1
    80000230:	ec478793          	addi	a5,a5,-316 # 800010f0 <__moddi3+0x48>
    80000234:	00448493          	addi	s1,s1,4 # 40600004 <STACK_SIZE+0x405f8004>
    80000238:	00178793          	addi	a5,a5,1
    8000023c:	00e48023          	sb	a4,0(s1)
    80000240:	0007c703          	lbu	a4,0(a5)
    80000244:	fe071ae3          	bnez	a4,80000238 <_ZL10expect_u64yyi.part.0+0xc0>
    80000248:	00040513          	mv	a0,s0
    8000024c:	de9ff0ef          	jal	80000034 <_Z5put_iIiEvT_>
    80000250:	00a00793          	li	a5,10
    80000254:	00f48023          	sb	a5,0(s1)
    80000258:	00002797          	auipc	a5,0x2
    8000025c:	87878793          	addi	a5,a5,-1928 # 80001ad0 <_ZL4sink>
    80000260:	0087b023          	sd	s0,0(a5)
    80000264:	0087b023          	sd	s0,0(a5)
    80000268:	ff9ff06f          	j	80000260 <_ZL10expect_u64yyi.part.0+0xe8>

000000008000026c <_ZL13fibonacci_reci>:
    8000026c:	00100793          	li	a5,1
    80000270:	52f50263          	beq	a0,a5,80000794 <_ZL13fibonacci_reci+0x528>
    80000274:	fff5071b          	addiw	a4,a0,-1
    80000278:	f0010113          	addi	sp,sp,-256
    8000027c:	ffe77713          	andi	a4,a4,-2
    80000280:	0e813823          	sd	s0,240(sp)
    80000284:	0f213023          	sd	s2,224(sp)
    80000288:	0d313c23          	sd	s3,216(sp)
    8000028c:	0d413823          	sd	s4,208(sp)
    80000290:	0b713c23          	sd	s7,184(sp)
    80000294:	0005079b          	sext.w	a5,a0
    80000298:	00000913          	li	s2,0
    8000029c:	0e113c23          	sd	ra,248(sp)
    800002a0:	00050993          	mv	s3,a0
    800002a4:	40e50bbb          	subw	s7,a0,a4
    800002a8:	00100813          	li	a6,1
    800002ac:	00090413          	mv	s0,s2
    800002b0:	fff78a1b          	addiw	s4,a5,-1
    800002b4:	37798e63          	beq	s3,s7,80000630 <_ZL13fibonacci_reci+0x3c4>
    800002b8:	ffe7879b          	addiw	a5,a5,-2
    800002bc:	ffe7f793          	andi	a5,a5,-2
    800002c0:	0b813823          	sd	s8,176(sp)
    800002c4:	0b913423          	sd	s9,168(sp)
    800002c8:	0ba13023          	sd	s10,160(sp)
    800002cc:	0e913423          	sd	s1,232(sp)
    800002d0:	0d513423          	sd	s5,200(sp)
    800002d4:	0d613023          	sd	s6,192(sp)
    800002d8:	09b13c23          	sd	s11,152(sp)
    800002dc:	40fa093b          	subw	s2,s4,a5
    800002e0:	00000c13          	li	s8,0
    800002e4:	00040d13          	mv	s10,s0
    800002e8:	000b8c93          	mv	s9,s7
    800002ec:	fffa041b          	addiw	s0,s4,-1
    800002f0:	000a079b          	sext.w	a5,s4
    800002f4:	45490063          	beq	s2,s4,80000734 <_ZL13fibonacci_reci+0x4c8>
    800002f8:	ffe7879b          	addiw	a5,a5,-2
    800002fc:	ffe7f793          	andi	a5,a5,-2
    80000300:	40f40dbb          	subw	s11,s0,a5
    80000304:	00000a93          	li	s5,0
    80000308:	000d0b93          	mv	s7,s10
    8000030c:	00090493          	mv	s1,s2
    80000310:	fff40b1b          	addiw	s6,s0,-1
    80000314:	0004079b          	sext.w	a5,s0
    80000318:	3e8d8863          	beq	s11,s0,80000708 <_ZL13fibonacci_reci+0x49c>
    8000031c:	ffe7879b          	addiw	a5,a5,-2
    80000320:	ffe7f793          	andi	a5,a5,-2
    80000324:	40fb073b          	subw	a4,s6,a5
    80000328:	000b8613          	mv	a2,s7
    8000032c:	000d8693          	mv	a3,s11
    80000330:	00070b93          	mv	s7,a4
    80000334:	00000d13          	li	s10,0
    80000338:	000a0713          	mv	a4,s4
    8000033c:	00098d93          	mv	s11,s3
    80000340:	00040a13          	mv	s4,s0
    80000344:	fffb041b          	addiw	s0,s6,-1
    80000348:	000b079b          	sext.w	a5,s6
    8000034c:	396b8e63          	beq	s7,s6,800006e8 <_ZL13fibonacci_reci+0x47c>
    80000350:	ffe7879b          	addiw	a5,a5,-2
    80000354:	ffe7f793          	andi	a5,a5,-2
    80000358:	40f409bb          	subw	s3,s0,a5
    8000035c:	00000913          	li	s2,0
    80000360:	00060e13          	mv	t3,a2
    80000364:	00070313          	mv	t1,a4
    80000368:	00068893          	mv	a7,a3
    8000036c:	000a0593          	mv	a1,s4
    80000370:	000c0693          	mv	a3,s8
    80000374:	000c8713          	mv	a4,s9
    80000378:	000d8613          	mv	a2,s11
    8000037c:	000b8c93          	mv	s9,s7
    80000380:	000d0d93          	mv	s11,s10
    80000384:	000a8c13          	mv	s8,s5
    80000388:	000b0d13          	mv	s10,s6
    8000038c:	00090a13          	mv	s4,s2
    80000390:	00048b93          	mv	s7,s1
    80000394:	00098b13          	mv	s6,s3
    80000398:	fff4049b          	addiw	s1,s0,-1
    8000039c:	0004079b          	sext.w	a5,s0
    800003a0:	308b0463          	beq	s6,s0,800006a8 <_ZL13fibonacci_reci+0x43c>
    800003a4:	ffe7879b          	addiw	a5,a5,-2
    800003a8:	ffe7f793          	andi	a5,a5,-2
    800003ac:	40f489bb          	subw	s3,s1,a5
    800003b0:	00000913          	li	s2,0
    800003b4:	00098793          	mv	a5,s3
    800003b8:	fff48e9b          	addiw	t4,s1,-1
    800003bc:	0004851b          	sext.w	a0,s1
    800003c0:	28f48a63          	beq	s1,a5,80000654 <_ZL13fibonacci_reci+0x3e8>
    800003c4:	ffe50f1b          	addiw	t5,a0,-2
    800003c8:	ffef7f13          	andi	t5,t5,-2
    800003cc:	41ee8f3b          	subw	t5,t4,t5
    800003d0:	ffd5029b          	addiw	t0,a0,-3
    800003d4:	ffb5051b          	addiw	a0,a0,-5
    800003d8:	03e13023          	sd	t5,32(sp)
    800003dc:	00000a93          	li	s5,0
    800003e0:	00078393          	mv	t2,a5
    800003e4:	00050f13          	mv	t5,a0
    800003e8:	02013783          	ld	a5,32(sp)
    800003ec:	fffe899b          	addiw	s3,t4,-1
    800003f0:	26fe8863          	beq	t4,a5,80000660 <_ZL13fibonacci_reci+0x3f4>
    800003f4:	ffe2f513          	andi	a0,t0,-2
    800003f8:	40a987bb          	subw	a5,s3,a0
    800003fc:	00f13023          	sd	a5,0(sp)
    80000400:	01c13423          	sd	t3,8(sp)
    80000404:	00613823          	sd	t1,16(sp)
    80000408:	00d13c23          	sd	a3,24(sp)
    8000040c:	000a8313          	mv	t1,s5
    80000410:	000c8693          	mv	a3,s9
    80000414:	000a0a93          	mv	s5,s4
    80000418:	000b8c93          	mv	s9,s7
    8000041c:	000b0e13          	mv	t3,s6
    80000420:	000f0793          	mv	a5,t5
    80000424:	00000f93          	li	t6,0
    80000428:	00090b93          	mv	s7,s2
    8000042c:	00040a13          	mv	s4,s0
    80000430:	00048b13          	mv	s6,s1
    80000434:	00013503          	ld	a0,0(sp)
    80000438:	0009841b          	sext.w	s0,s3
    8000043c:	22a98a63          	beq	s3,a0,80000670 <_ZL13fibonacci_reci+0x404>
    80000440:	ffc4049b          	addiw	s1,s0,-4
    80000444:	ffe7f513          	andi	a0,a5,-2
    80000448:	ffe4041b          	addiw	s0,s0,-2
    8000044c:	40a484bb          	subw	s1,s1,a0
    80000450:	00000913          	li	s2,0
    80000454:	00040513          	mv	a0,s0
    80000458:	08c13423          	sd	a2,136(sp)
    8000045c:	08e13023          	sd	a4,128(sp)
    80000460:	06f13c23          	sd	a5,120(sp)
    80000464:	06513823          	sd	t0,112(sp)
    80000468:	07e13423          	sd	t5,104(sp)
    8000046c:	06713023          	sd	t2,96(sp)
    80000470:	05c13c23          	sd	t3,88(sp)
    80000474:	05f13823          	sd	t6,80(sp)
    80000478:	04613423          	sd	t1,72(sp)
    8000047c:	05d13023          	sd	t4,64(sp)
    80000480:	02d13c23          	sd	a3,56(sp)
    80000484:	02b13823          	sd	a1,48(sp)
    80000488:	03113423          	sd	a7,40(sp)
    8000048c:	ffe4041b          	addiw	s0,s0,-2
    80000490:	dddff0ef          	jal	8000026c <_ZL13fibonacci_reci>
    80000494:	02813883          	ld	a7,40(sp)
    80000498:	03013583          	ld	a1,48(sp)
    8000049c:	03813683          	ld	a3,56(sp)
    800004a0:	04013e83          	ld	t4,64(sp)
    800004a4:	04813303          	ld	t1,72(sp)
    800004a8:	05013f83          	ld	t6,80(sp)
    800004ac:	05813e03          	ld	t3,88(sp)
    800004b0:	06013383          	ld	t2,96(sp)
    800004b4:	06813f03          	ld	t5,104(sp)
    800004b8:	07013283          	ld	t0,112(sp)
    800004bc:	07813783          	ld	a5,120(sp)
    800004c0:	08013703          	ld	a4,128(sp)
    800004c4:	08813603          	ld	a2,136(sp)
    800004c8:	00a90933          	add	s2,s2,a0
    800004cc:	00100813          	li	a6,1
    800004d0:	f88492e3          	bne	s1,s0,80000454 <_ZL13fibonacci_reci+0x1e8>
    800004d4:	0017f513          	andi	a0,a5,1
    800004d8:	01f50533          	add	a0,a0,t6
    800004dc:	ffe9899b          	addiw	s3,s3,-2
    800004e0:	01250fb3          	add	t6,a0,s2
    800004e4:	ffe7879b          	addiw	a5,a5,-2
    800004e8:	f50996e3          	bne	s3,a6,80000434 <_ZL13fibonacci_reci+0x1c8>
    800004ec:	000a0413          	mv	s0,s4
    800004f0:	000b0493          	mv	s1,s6
    800004f4:	000a8a13          	mv	s4,s5
    800004f8:	000b8913          	mv	s2,s7
    800004fc:	00030a93          	mv	s5,t1
    80000500:	000c8b93          	mv	s7,s9
    80000504:	000e0b13          	mv	s6,t3
    80000508:	00068c93          	mv	s9,a3
    8000050c:	01013303          	ld	t1,16(sp)
    80000510:	01813683          	ld	a3,24(sp)
    80000514:	00813e03          	ld	t3,8(sp)
    80000518:	00100513          	li	a0,1
    8000051c:	00af8533          	add	a0,t6,a0
    80000520:	ffee8e9b          	addiw	t4,t4,-2
    80000524:	00aa8ab3          	add	s5,s5,a0
    80000528:	ffe2829b          	addiw	t0,t0,-2
    8000052c:	ffef0f1b          	addiw	t5,t5,-2
    80000530:	eb0e9ce3          	bne	t4,a6,800003e8 <_ZL13fibonacci_reci+0x17c>
    80000534:	00038793          	mv	a5,t2
    80000538:	00100513          	li	a0,1
    8000053c:	00aa8533          	add	a0,s5,a0
    80000540:	ffe4849b          	addiw	s1,s1,-2
    80000544:	00a90933          	add	s2,s2,a0
    80000548:	e70498e3          	bne	s1,a6,800003b8 <_ZL13fibonacci_reci+0x14c>
    8000054c:	00100793          	li	a5,1
    80000550:	00f907b3          	add	a5,s2,a5
    80000554:	ffe4041b          	addiw	s0,s0,-2
    80000558:	00fa0a33          	add	s4,s4,a5
    8000055c:	e3041ee3          	bne	s0,a6,80000398 <_ZL13fibonacci_reci+0x12c>
    80000560:	000c0a93          	mv	s5,s8
    80000564:	000d0b13          	mv	s6,s10
    80000568:	00068c13          	mv	s8,a3
    8000056c:	000d8d13          	mv	s10,s11
    80000570:	000a0913          	mv	s2,s4
    80000574:	000b8493          	mv	s1,s7
    80000578:	00060d93          	mv	s11,a2
    8000057c:	000c8b93          	mv	s7,s9
    80000580:	00088693          	mv	a3,a7
    80000584:	00070c93          	mv	s9,a4
    80000588:	00058a13          	mv	s4,a1
    8000058c:	00030713          	mv	a4,t1
    80000590:	000e0613          	mv	a2,t3
    80000594:	00100793          	li	a5,1
    80000598:	00f907b3          	add	a5,s2,a5
    8000059c:	ffeb0b1b          	addiw	s6,s6,-2
    800005a0:	00fd0d33          	add	s10,s10,a5
    800005a4:	db0b10e3          	bne	s6,a6,80000344 <_ZL13fibonacci_reci+0xd8>
    800005a8:	000a0413          	mv	s0,s4
    800005ac:	000d8993          	mv	s3,s11
    800005b0:	00060b93          	mv	s7,a2
    800005b4:	00070a13          	mv	s4,a4
    800005b8:	00068d93          	mv	s11,a3
    800005bc:	00100793          	li	a5,1
    800005c0:	00fd07b3          	add	a5,s10,a5
    800005c4:	ffe4041b          	addiw	s0,s0,-2
    800005c8:	00fa8ab3          	add	s5,s5,a5
    800005cc:	d50412e3          	bne	s0,a6,80000310 <_ZL13fibonacci_reci+0xa4>
    800005d0:	00100793          	li	a5,1
    800005d4:	00fa87b3          	add	a5,s5,a5
    800005d8:	ffea0a1b          	addiw	s4,s4,-2
    800005dc:	000b8d13          	mv	s10,s7
    800005e0:	00048913          	mv	s2,s1
    800005e4:	00fc0c33          	add	s8,s8,a5
    800005e8:	d10a12e3          	bne	s4,a6,800002ec <_ZL13fibonacci_reci+0x80>
    800005ec:	00100793          	li	a5,1
    800005f0:	000d0413          	mv	s0,s10
    800005f4:	00fc07b3          	add	a5,s8,a5
    800005f8:	ffe9899b          	addiw	s3,s3,-2
    800005fc:	000c8b93          	mv	s7,s9
    80000600:	00f40433          	add	s0,s0,a5
    80000604:	15098863          	beq	s3,a6,80000754 <_ZL13fibonacci_reci+0x4e8>
    80000608:	0009879b          	sext.w	a5,s3
    8000060c:	0e813483          	ld	s1,232(sp)
    80000610:	0c813a83          	ld	s5,200(sp)
    80000614:	0c013b03          	ld	s6,192(sp)
    80000618:	0b013c03          	ld	s8,176(sp)
    8000061c:	0a813c83          	ld	s9,168(sp)
    80000620:	0a013d03          	ld	s10,160(sp)
    80000624:	09813d83          	ld	s11,152(sp)
    80000628:	fff78a1b          	addiw	s4,a5,-1
    8000062c:	c97996e3          	bne	s3,s7,800002b8 <_ZL13fibonacci_reci+0x4c>
    80000630:	0f813083          	ld	ra,248(sp)
    80000634:	00140513          	addi	a0,s0,1
    80000638:	0f013403          	ld	s0,240(sp)
    8000063c:	0e013903          	ld	s2,224(sp)
    80000640:	0d813983          	ld	s3,216(sp)
    80000644:	0d013a03          	ld	s4,208(sp)
    80000648:	0b813b83          	ld	s7,184(sp)
    8000064c:	10010113          	addi	sp,sp,256
    80000650:	00008067          	ret
    80000654:	00190913          	addi	s2,s2,1
    80000658:	00000793          	li	a5,0
    8000065c:	ef5ff06f          	j	80000550 <_ZL13fibonacci_reci+0x2e4>
    80000660:	00038793          	mv	a5,t2
    80000664:	001a8a93          	addi	s5,s5,1
    80000668:	00000513          	li	a0,0
    8000066c:	ed1ff06f          	j	8000053c <_ZL13fibonacci_reci+0x2d0>
    80000670:	000a0413          	mv	s0,s4
    80000674:	000b0493          	mv	s1,s6
    80000678:	000a8a13          	mv	s4,s5
    8000067c:	000b8913          	mv	s2,s7
    80000680:	00030a93          	mv	s5,t1
    80000684:	000c8b93          	mv	s7,s9
    80000688:	000e0b13          	mv	s6,t3
    8000068c:	00068c93          	mv	s9,a3
    80000690:	01013303          	ld	t1,16(sp)
    80000694:	01813683          	ld	a3,24(sp)
    80000698:	00813e03          	ld	t3,8(sp)
    8000069c:	001f8f93          	addi	t6,t6,1
    800006a0:	00000513          	li	a0,0
    800006a4:	e79ff06f          	j	8000051c <_ZL13fibonacci_reci+0x2b0>
    800006a8:	000a0913          	mv	s2,s4
    800006ac:	000c0a93          	mv	s5,s8
    800006b0:	000d0b13          	mv	s6,s10
    800006b4:	00068c13          	mv	s8,a3
    800006b8:	000d8d13          	mv	s10,s11
    800006bc:	000b8493          	mv	s1,s7
    800006c0:	00060d93          	mv	s11,a2
    800006c4:	000c8b93          	mv	s7,s9
    800006c8:	00088693          	mv	a3,a7
    800006cc:	00070c93          	mv	s9,a4
    800006d0:	00058a13          	mv	s4,a1
    800006d4:	00030713          	mv	a4,t1
    800006d8:	000e0613          	mv	a2,t3
    800006dc:	00190913          	addi	s2,s2,1
    800006e0:	00000793          	li	a5,0
    800006e4:	eb5ff06f          	j	80000598 <_ZL13fibonacci_reci+0x32c>
    800006e8:	000a0413          	mv	s0,s4
    800006ec:	000d8993          	mv	s3,s11
    800006f0:	00060b93          	mv	s7,a2
    800006f4:	00070a13          	mv	s4,a4
    800006f8:	00068d93          	mv	s11,a3
    800006fc:	001d0d13          	addi	s10,s10,1
    80000700:	00000793          	li	a5,0
    80000704:	ebdff06f          	j	800005c0 <_ZL13fibonacci_reci+0x354>
    80000708:	001a8a93          	addi	s5,s5,1
    8000070c:	00000793          	li	a5,0
    80000710:	00fa87b3          	add	a5,s5,a5
    80000714:	ffea0a1b          	addiw	s4,s4,-2
    80000718:	000b8d13          	mv	s10,s7
    8000071c:	00048913          	mv	s2,s1
    80000720:	00fc0c33          	add	s8,s8,a5
    80000724:	ed0a04e3          	beq	s4,a6,800005ec <_ZL13fibonacci_reci+0x380>
    80000728:	fffa041b          	addiw	s0,s4,-1
    8000072c:	000a079b          	sext.w	a5,s4
    80000730:	bd4914e3          	bne	s2,s4,800002f8 <_ZL13fibonacci_reci+0x8c>
    80000734:	001c0c13          	addi	s8,s8,1
    80000738:	00000793          	li	a5,0
    8000073c:	000d0413          	mv	s0,s10
    80000740:	00fc07b3          	add	a5,s8,a5
    80000744:	ffe9899b          	addiw	s3,s3,-2
    80000748:	000c8b93          	mv	s7,s9
    8000074c:	00f40433          	add	s0,s0,a5
    80000750:	eb099ce3          	bne	s3,a6,80000608 <_ZL13fibonacci_reci+0x39c>
    80000754:	0f813083          	ld	ra,248(sp)
    80000758:	00140513          	addi	a0,s0,1
    8000075c:	0f013403          	ld	s0,240(sp)
    80000760:	0e813483          	ld	s1,232(sp)
    80000764:	0c813a83          	ld	s5,200(sp)
    80000768:	0c013b03          	ld	s6,192(sp)
    8000076c:	0b013c03          	ld	s8,176(sp)
    80000770:	0a813c83          	ld	s9,168(sp)
    80000774:	0a013d03          	ld	s10,160(sp)
    80000778:	09813d83          	ld	s11,152(sp)
    8000077c:	0e013903          	ld	s2,224(sp)
    80000780:	0d813983          	ld	s3,216(sp)
    80000784:	0d013a03          	ld	s4,208(sp)
    80000788:	0b813b83          	ld	s7,184(sp)
    8000078c:	10010113          	addi	sp,sp,256
    80000790:	00008067          	ret
    80000794:	00100513          	li	a0,1
    80000798:	00008067          	ret

000000008000079c <_ZL8mix_callyyi>:
    8000079c:	fa010113          	addi	sp,sp,-96
    800007a0:	05213023          	sd	s2,64(sp)
    800007a4:	03313c23          	sd	s3,56(sp)
    800007a8:	04113c23          	sd	ra,88(sp)
    800007ac:	00050913          	mv	s2,a0
    800007b0:	00058993          	mv	s3,a1
    800007b4:	04061063          	bnez	a2,800007f4 <_ZL8mix_callyyi+0x58>
    800007b8:	fff3c7b7          	lui	a5,0xfff3c
    800007bc:	6ef78793          	addi	a5,a5,1775 # fffffffffff3c6ef <_stack_top+0xffffffff7ff32c0f>
    800007c0:	00c79793          	slli	a5,a5,0xc
    800007c4:	37378793          	addi	a5,a5,883
    800007c8:	01079793          	slli	a5,a5,0x10
    800007cc:	e9578793          	addi	a5,a5,-363
    800007d0:	05813083          	ld	ra,88(sp)
    800007d4:	00f79793          	slli	a5,a5,0xf
    800007d8:	c1578793          	addi	a5,a5,-1003
    800007dc:	00f587b3          	add	a5,a1,a5
    800007e0:	04013903          	ld	s2,64(sp)
    800007e4:	03813983          	ld	s3,56(sp)
    800007e8:	00a7c533          	xor	a0,a5,a0
    800007ec:	06010113          	addi	sp,sp,96
    800007f0:	00008067          	ret
    800007f4:	0046159b          	slliw	a1,a2,0x4
    800007f8:	04913423          	sd	s1,72(sp)
    800007fc:	03413823          	sd	s4,48(sp)
    80000800:	03513423          	sd	s5,40(sp)
    80000804:	00c58a3b          	addw	s4,a1,a2
    80000808:	01713c23          	sd	s7,24(sp)
    8000080c:	fff60b9b          	addiw	s7,a2,-1
    80000810:	000a0593          	mv	a1,s4
    80000814:	00060493          	mv	s1,a2
    80000818:	01360ab3          	add	s5,a2,s3
    8000081c:	00aa4a33          	xor	s4,s4,a0
    80000820:	060b9863          	bnez	s7,80000890 <_ZL8mix_callyyi+0xf4>
    80000824:	fff3c7b7          	lui	a5,0xfff3c
    80000828:	6ef78793          	addi	a5,a5,1775 # fffffffffff3c6ef <_stack_top+0xffffffff7ff32c0f>
    8000082c:	00c79793          	slli	a5,a5,0xc
    80000830:	37378793          	addi	a5,a5,883
    80000834:	01079793          	slli	a5,a5,0x10
    80000838:	e9578793          	addi	a5,a5,-363
    8000083c:	00f79793          	slli	a5,a5,0xf
    80000840:	c1578793          	addi	a5,a5,-1003
    80000844:	00fa07b3          	add	a5,s4,a5
    80000848:	0157c733          	xor	a4,a5,s5
    8000084c:	00199793          	slli	a5,s3,0x1
    80000850:	013785b3          	add	a1,a5,s3
    80000854:	05813083          	ld	ra,88(sp)
    80000858:	00958633          	add	a2,a1,s1
    8000085c:	01264533          	xor	a0,a2,s2
    80000860:	00371793          	slli	a5,a4,0x3
    80000864:	00f54533          	xor	a0,a0,a5
    80000868:	00575713          	srli	a4,a4,0x5
    8000086c:	04813483          	ld	s1,72(sp)
    80000870:	03013a03          	ld	s4,48(sp)
    80000874:	02813a83          	ld	s5,40(sp)
    80000878:	01813b83          	ld	s7,24(sp)
    8000087c:	04013903          	ld	s2,64(sp)
    80000880:	03813983          	ld	s3,56(sp)
    80000884:	00e54533          	xor	a0,a0,a4
    80000888:	06010113          	addi	sp,sp,96
    8000088c:	00008067          	ret
    80000890:	03613023          	sd	s6,32(sp)
    80000894:	ffe6079b          	addiw	a5,a2,-2
    80000898:	fef58b1b          	addiw	s6,a1,-17
    8000089c:	014b8bb3          	add	s7,s7,s4
    800008a0:	015b4b33          	xor	s6,s6,s5
    800008a4:	04079863          	bnez	a5,800008f4 <_ZL8mix_callyyi+0x158>
    800008a8:	fff3c7b7          	lui	a5,0xfff3c
    800008ac:	6ef78793          	addi	a5,a5,1775 # fffffffffff3c6ef <_stack_top+0xffffffff7ff32c0f>
    800008b0:	00c79793          	slli	a5,a5,0xc
    800008b4:	37378793          	addi	a5,a5,883
    800008b8:	01079793          	slli	a5,a5,0x10
    800008bc:	e9578793          	addi	a5,a5,-363
    800008c0:	00f79793          	slli	a5,a5,0xf
    800008c4:	c1578793          	addi	a5,a5,-1003
    800008c8:	00fb0733          	add	a4,s6,a5
    800008cc:	01774733          	xor	a4,a4,s7
    800008d0:	001a1793          	slli	a5,s4,0x1
    800008d4:	017787b3          	add	a5,a5,s7
    800008d8:	00371693          	slli	a3,a4,0x3
    800008dc:	0157c7b3          	xor	a5,a5,s5
    800008e0:	00d7c7b3          	xor	a5,a5,a3
    800008e4:	00575713          	srli	a4,a4,0x5
    800008e8:	02013b03          	ld	s6,32(sp)
    800008ec:	00e7c733          	xor	a4,a5,a4
    800008f0:	f5dff06f          	j	8000084c <_ZL8mix_callyyi+0xb0>
    800008f4:	04813823          	sd	s0,80(sp)
    800008f8:	01813823          	sd	s8,16(sp)
    800008fc:	fde5841b          	addiw	s0,a1,-34
    80000900:	ffd6051b          	addiw	a0,a2,-3
    80000904:	01678c33          	add	s8,a5,s6
    80000908:	01744433          	xor	s0,s0,s7
    8000090c:	04051a63          	bnez	a0,80000960 <_ZL8mix_callyyi+0x1c4>
    80000910:	fff3c7b7          	lui	a5,0xfff3c
    80000914:	6ef78793          	addi	a5,a5,1775 # fffffffffff3c6ef <_stack_top+0xffffffff7ff32c0f>
    80000918:	00c79793          	slli	a5,a5,0xc
    8000091c:	37378793          	addi	a5,a5,883
    80000920:	01079793          	slli	a5,a5,0x10
    80000924:	e9578793          	addi	a5,a5,-363
    80000928:	00f79793          	slli	a5,a5,0xf
    8000092c:	c1578793          	addi	a5,a5,-1003
    80000930:	00f40733          	add	a4,s0,a5
    80000934:	01874733          	xor	a4,a4,s8
    80000938:	001b1793          	slli	a5,s6,0x1
    8000093c:	018787b3          	add	a5,a5,s8
    80000940:	00371693          	slli	a3,a4,0x3
    80000944:	0177c7b3          	xor	a5,a5,s7
    80000948:	00d7c7b3          	xor	a5,a5,a3
    8000094c:	00575713          	srli	a4,a4,0x5
    80000950:	05013403          	ld	s0,80(sp)
    80000954:	01013c03          	ld	s8,16(sp)
    80000958:	00e7c733          	xor	a4,a5,a4
    8000095c:	f75ff06f          	j	800008d0 <_ZL8mix_callyyi+0x134>
    80000960:	01913423          	sd	s9,8(sp)
    80000964:	fcd5859b          	addiw	a1,a1,-51
    80000968:	00850cb3          	add	s9,a0,s0
    8000096c:	000c8513          	mv	a0,s9
    80000970:	ffc6061b          	addiw	a2,a2,-4
    80000974:	0185c5b3          	xor	a1,a1,s8
    80000978:	e25ff0ef          	jal	8000079c <_ZL8mix_callyyi>
    8000097c:	00141413          	slli	s0,s0,0x1
    80000980:	01940733          	add	a4,s0,s9
    80000984:	00351793          	slli	a5,a0,0x3
    80000988:	01874733          	xor	a4,a4,s8
    8000098c:	00f74733          	xor	a4,a4,a5
    80000990:	00555513          	srli	a0,a0,0x5
    80000994:	00813c83          	ld	s9,8(sp)
    80000998:	00a74733          	xor	a4,a4,a0
    8000099c:	f9dff06f          	j	80000938 <_ZL8mix_callyyi+0x19c>

00000000800009a0 <main>:
    800009a0:	f3010113          	addi	sp,sp,-208
    800009a4:	40600737          	lui	a4,0x40600
    800009a8:	0c813023          	sd	s0,192(sp)
    800009ac:	0c113423          	sd	ra,200(sp)
    800009b0:	0a913c23          	sd	s1,184(sp)
    800009b4:	0b213823          	sd	s2,176(sp)
    800009b8:	0b313423          	sd	s3,168(sp)
    800009bc:	0b413023          	sd	s4,160(sp)
    800009c0:	09513c23          	sd	s5,152(sp)
    800009c4:	09613823          	sd	s6,144(sp)
    800009c8:	09713423          	sd	s7,136(sp)
    800009cc:	09813023          	sd	s8,128(sp)
    800009d0:	06300413          	li	s0,99
    800009d4:	00000797          	auipc	a5,0x0
    800009d8:	73c78793          	addi	a5,a5,1852 # 80001110 <__moddi3+0x68>
    800009dc:	00470713          	addi	a4,a4,4 # 40600004 <STACK_SIZE+0x405f8004>
    800009e0:	00178793          	addi	a5,a5,1
    800009e4:	00870023          	sb	s0,0(a4)
    800009e8:	0007c403          	lbu	s0,0(a5)
    800009ec:	fe041ae3          	bnez	s0,800009e0 <main+0x40>
    800009f0:	002477b7          	lui	a5,0x247
    800009f4:	011118b7          	lui	a7,0x1111
    800009f8:	8ad78793          	addi	a5,a5,-1875 # 2468ad <STACK_SIZE+0x23e8ad>
    800009fc:	11188893          	addi	a7,a7,273 # 1111111 <STACK_SIZE+0x1109111>
    80000a00:	00e79793          	slli	a5,a5,0xe
    80000a04:	00c89893          	slli	a7,a7,0xc
    80000a08:	c4d78793          	addi	a5,a5,-947
    80000a0c:	11188893          	addi	a7,a7,273
    80000a10:	00c79793          	slli	a5,a5,0xc
    80000a14:	00c89893          	slli	a7,a7,0xc
    80000a18:	5e778793          	addi	a5,a5,1511
    80000a1c:	11188893          	addi	a7,a7,273
    80000a20:	00d79793          	slli	a5,a5,0xd
    80000a24:	00c89893          	slli	a7,a7,0xc
    80000a28:	00000613          	li	a2,0
    80000a2c:	00000693          	li	a3,0
    80000a30:	00000513          	li	a0,0
    80000a34:	ef078793          	addi	a5,a5,-272
    80000a38:	11188893          	addi	a7,a7,273
    80000a3c:	06000813          	li	a6,96
    80000a40:	0180006f          	j	80000a58 <main+0xb8>
    80000a44:	0117c733          	xor	a4,a5,a7
    80000a48:	00e50533          	add	a0,a0,a4
    80000a4c:	00168693          	addi	a3,a3,1
    80000a50:	00d60613          	addi	a2,a2,13
    80000a54:	05068263          	beq	a3,a6,80000a98 <main+0xf8>
    80000a58:	00d78733          	add	a4,a5,a3
    80000a5c:	00d71793          	slli	a5,a4,0xd
    80000a60:	00e7c7b3          	xor	a5,a5,a4
    80000a64:	0077d713          	srli	a4,a5,0x7
    80000a68:	00e7c7b3          	xor	a5,a5,a4
    80000a6c:	01179713          	slli	a4,a5,0x11
    80000a70:	0077f593          	andi	a1,a5,7
    80000a74:	00e7c7b3          	xor	a5,a5,a4
    80000a78:	fc0586e3          	beqz	a1,80000a44 <main+0xa4>
    80000a7c:	0047f713          	andi	a4,a5,4
    80000a80:	46071063          	bnez	a4,80000ee0 <main+0x540>
    80000a84:	00f60733          	add	a4,a2,a5
    80000a88:	00168693          	addi	a3,a3,1
    80000a8c:	00e54533          	xor	a0,a0,a4
    80000a90:	00d60613          	addi	a2,a2,13
    80000a94:	fd0692e3          	bne	a3,a6,80000a58 <main+0xb8>
    80000a98:	ff91e5b7          	lui	a1,0xff91e
    80000a9c:	27f58593          	addi	a1,a1,639 # ffffffffff91e27f <_stack_top+0xffffffff7f91479f>
    80000aa0:	00c59593          	slli	a1,a1,0xc
    80000aa4:	28358593          	addi	a1,a1,643
    80000aa8:	00e59593          	slli	a1,a1,0xe
    80000aac:	66d58593          	addi	a1,a1,1645
    80000ab0:	00e59593          	slli	a1,a1,0xe
    80000ab4:	62c58593          	addi	a1,a1,1580
    80000ab8:	46b51263          	bne	a0,a1,80000f1c <main+0x57c>
    80000abc:	00c00513          	li	a0,12
    80000ac0:	facff0ef          	jal	8000026c <_ZL13fibonacci_reci>
    80000ac4:	00050493          	mv	s1,a0
    80000ac8:	000055b7          	lui	a1,0x5
    80000acc:	00001537          	lui	a0,0x1
    80000ad0:	00700613          	li	a2,7
    80000ad4:	60958593          	addi	a1,a1,1545 # 5609 <STACK_SIZE-0x29f7>
    80000ad8:	2b550513          	addi	a0,a0,693 # 12b5 <STACK_SIZE-0x6d4b>
    80000adc:	cc1ff0ef          	jal	8000079c <_ZL8mix_callyyi>
    80000ae0:	00555713          	srli	a4,a0,0x5
    80000ae4:	00351793          	slli	a5,a0,0x3
    80000ae8:	000076b7          	lui	a3,0x7
    80000aec:	00e7c7b3          	xor	a5,a5,a4
    80000af0:	e8e68693          	addi	a3,a3,-370 # 6e8e <STACK_SIZE-0x1172>
    80000af4:	00d7c7b3          	xor	a5,a5,a3
    80000af8:	00379813          	slli	a6,a5,0x3
    80000afc:	09000713          	li	a4,144
    80000b00:	0057d793          	srli	a5,a5,0x5
    80000b04:	00f84833          	xor	a6,a6,a5
    80000b08:	4ae49463          	bne	s1,a4,80000fb0 <main+0x610>
    80000b0c:	ffe5d7b7          	lui	a5,0xffe5d
    80000b10:	eed78793          	addi	a5,a5,-275 # ffffffffffe5ceed <_stack_top+0xffffffff7fe5340d>
    80000b14:	01079793          	slli	a5,a5,0x10
    80000b18:	c1978793          	addi	a5,a5,-999
    80000b1c:	00c79793          	slli	a5,a5,0xc
    80000b20:	6cf78793          	addi	a5,a5,1743
    80000b24:	00c79793          	slli	a5,a5,0xc
    80000b28:	00100693          	li	a3,1
    80000b2c:	03c69693          	slli	a3,a3,0x3c
    80000b30:	01678793          	addi	a5,a5,22
    80000b34:	00068713          	mv	a4,a3
    80000b38:	00000497          	auipc	s1,0x0
    80000b3c:	69848493          	addi	s1,s1,1688 # 800011d0 <_ZL5mem_a>
    80000b40:	08068693          	addi	a3,a3,128
    80000b44:	42f81c63          	bne	a6,a5,80000f7c <main+0x5dc>
    80000b48:	0007079b          	sext.w	a5,a4
    80000b4c:	00379793          	slli	a5,a5,0x3
    80000b50:	00f487b3          	add	a5,s1,a5
    80000b54:	00e7b023          	sd	a4,0(a5)
    80000b58:	4007b023          	sd	zero,1024(a5)
    80000b5c:	00170713          	addi	a4,a4,1
    80000b60:	fed714e3          	bne	a4,a3,80000b48 <main+0x1a8>
    80000b64:	00500593          	li	a1,5
    80000b68:	00100693          	li	a3,1
    80000b6c:	06000813          	li	a6,96
    80000b70:	fff6879b          	addiw	a5,a3,-1
    80000b74:	00379793          	slli	a5,a5,0x3
    80000b78:	00f487b3          	add	a5,s1,a5
    80000b7c:	0007b603          	ld	a2,0(a5)
    80000b80:	00369713          	slli	a4,a3,0x3
    80000b84:	00e48733          	add	a4,s1,a4
    80000b88:	00b60633          	add	a2,a2,a1
    80000b8c:	00c73023          	sd	a2,0(a4)
    80000b90:	00073603          	ld	a2,0(a4)
    80000b94:	0007b503          	ld	a0,0(a5)
    80000b98:	0016869b          	addiw	a3,a3,1
    80000b9c:	00558593          	addi	a1,a1,5
    80000ba0:	00a64633          	xor	a2,a2,a0
    80000ba4:	40c7b023          	sd	a2,1024(a5)
    80000ba8:	4007b603          	ld	a2,1024(a5)
    80000bac:	0007b783          	ld	a5,0(a5)
    80000bb0:	00f607b3          	add	a5,a2,a5
    80000bb4:	40f73023          	sd	a5,1024(a4)
    80000bb8:	fb069ce3          	bne	a3,a6,80000b70 <main+0x1d0>
    80000bbc:	00100593          	li	a1,1
    80000bc0:	03859593          	slli	a1,a1,0x38
    80000bc4:	2f84b503          	ld	a0,760(s1)
    80000bc8:	59158593          	addi	a1,a1,1425
    80000bcc:	00459593          	slli	a1,a1,0x4
    80000bd0:	3ab51263          	bne	a0,a1,80000f74 <main+0x5d4>
    80000bd4:	00100593          	li	a1,1
    80000bd8:	02f59593          	slli	a1,a1,0x2f
    80000bdc:	00358593          	addi	a1,a1,3
    80000be0:	6f84b503          	ld	a0,1784(s1)
    80000be4:	00d59593          	slli	a1,a1,0xd
    80000be8:	55a58593          	addi	a1,a1,1370
    80000bec:	00000793          	li	a5,0
    80000bf0:	00001917          	auipc	s2,0x1
    80000bf4:	5e090913          	addi	s2,s2,1504 # 800021d0 <_stack_bottom+0x6f0>
    80000bf8:	10000613          	li	a2,256
    80000bfc:	36b51863          	bne	a0,a1,80000f6c <main+0x5cc>
    80000c00:	00f44733          	xor	a4,s0,a5
    80000c04:	00f906b3          	add	a3,s2,a5
    80000c08:	0ff77713          	zext.b	a4,a4
    80000c0c:	00d4041b          	addiw	s0,s0,13
    80000c10:	80e68023          	sb	a4,-2048(a3)
    80000c14:	0017879b          	addiw	a5,a5,1
    80000c18:	0ff47413          	zext.b	s0,s0
    80000c1c:	fec792e3          	bne	a5,a2,80000c00 <main+0x260>
    80000c20:	ffffb737          	lui	a4,0xffffb
    80000c24:	bcd70713          	addi	a4,a4,-1075 # ffffffffffffabcd <_stack_top+0xffffffff7fff10ed>
    80000c28:	1357a7b7          	lui	a5,0x1357a
    80000c2c:	82e91323          	sh	a4,-2010(s2)
    80000c30:	bdf78793          	addi	a5,a5,-1057 # 13579bdf <STACK_SIZE+0x13571bdf>
    80000c34:	84f92a23          	sw	a5,-1964(s2)
    80000c38:	00000797          	auipc	a5,0x0
    80000c3c:	5887b783          	ld	a5,1416(a5) # 800011c0 <__moddi3+0x118>
    80000c40:	8af93c23          	sd	a5,-1864(s2)
    80000c44:	00000713          	li	a4,0
    80000c48:	00000793          	li	a5,0
    80000c4c:	10000613          	li	a2,256
    80000c50:	00f906b3          	add	a3,s2,a5
    80000c54:	8006c683          	lbu	a3,-2048(a3)
    80000c58:	0017879b          	addiw	a5,a5,1
    80000c5c:	00d70733          	add	a4,a4,a3
    80000c60:	fec798e3          	bne	a5,a2,80000c50 <main+0x2b0>
    80000c64:	82695783          	lhu	a5,-2010(s2)
    80000c68:	0000b5b7          	lui	a1,0xb
    80000c6c:	bcd58593          	addi	a1,a1,-1075 # abcd <STACK_SIZE+0x2bcd>
    80000c70:	03079513          	slli	a0,a5,0x30
    80000c74:	03055513          	srli	a0,a0,0x30
    80000c78:	2eb79663          	bne	a5,a1,80000f64 <main+0x5c4>
    80000c7c:	85492503          	lw	a0,-1964(s2)
    80000c80:	1357a5b7          	lui	a1,0x1357a
    80000c84:	bdf58593          	addi	a1,a1,-1057 # 13579bdf <STACK_SIZE+0x13571bdf>
    80000c88:	02051513          	slli	a0,a0,0x20
    80000c8c:	02055513          	srli	a0,a0,0x20
    80000c90:	2cb51663          	bne	a0,a1,80000f5c <main+0x5bc>
    80000c94:	000925b7          	lui	a1,0x92
    80000c98:	a2b58593          	addi	a1,a1,-1493 # 91a2b <STACK_SIZE+0x89a2b>
    80000c9c:	00c59593          	slli	a1,a1,0xc
    80000ca0:	3c558593          	addi	a1,a1,965
    80000ca4:	00d59593          	slli	a1,a1,0xd
    80000ca8:	abd58593          	addi	a1,a1,-1347
    80000cac:	8b893503          	ld	a0,-1864(s2)
    80000cb0:	00c59593          	slli	a1,a1,0xc
    80000cb4:	def58593          	addi	a1,a1,-529
    80000cb8:	28b51e63          	bne	a0,a1,80000f54 <main+0x5b4>
    80000cbc:	000075b7          	lui	a1,0x7
    80000cc0:	36058593          	addi	a1,a1,864 # 7360 <STACK_SIZE-0xca0>
    80000cc4:	28b71263          	bne	a4,a1,80000f48 <main+0x5a8>
    80000cc8:	00000797          	auipc	a5,0x0
    80000ccc:	47878793          	addi	a5,a5,1144 # 80001140 <__moddi3+0x98>
    80000cd0:	0007b603          	ld	a2,0(a5)
    80000cd4:	0087b683          	ld	a3,8(a5)
    80000cd8:	0107b703          	ld	a4,16(a5)
    80000cdc:	00c13023          	sd	a2,0(sp)
    80000ce0:	0187b603          	ld	a2,24(a5)
    80000ce4:	00d13423          	sd	a3,8(sp)
    80000ce8:	0207b683          	ld	a3,32(a5)
    80000cec:	00e13823          	sd	a4,16(sp)
    80000cf0:	0287b703          	ld	a4,40(a5)
    80000cf4:	00c13c23          	sd	a2,24(sp)
    80000cf8:	0307b603          	ld	a2,48(a5)
    80000cfc:	02d13023          	sd	a3,32(sp)
    80000d00:	0387b683          	ld	a3,56(a5)
    80000d04:	02e13423          	sd	a4,40(sp)
    80000d08:	0407b703          	ld	a4,64(a5)
    80000d0c:	02c13823          	sd	a2,48(sp)
    80000d10:	0487b603          	ld	a2,72(a5)
    80000d14:	02d13c23          	sd	a3,56(sp)
    80000d18:	0507b683          	ld	a3,80(a5)
    80000d1c:	04e13023          	sd	a4,64(sp)
    80000d20:	0587b703          	ld	a4,88(a5)
    80000d24:	04c13423          	sd	a2,72(sp)
    80000d28:	0607b603          	ld	a2,96(a5)
    80000d2c:	04d13823          	sd	a3,80(sp)
    80000d30:	0687b683          	ld	a3,104(a5)
    80000d34:	04e13c23          	sd	a4,88(sp)
    80000d38:	0707b703          	ld	a4,112(a5)
    80000d3c:	06c13023          	sd	a2,96(sp)
    80000d40:	0787b783          	ld	a5,120(a5)
    80000d44:	06d13423          	sd	a3,104(sp)
    80000d48:	06e13823          	sd	a4,112(sp)
    80000d4c:	06f13c23          	sd	a5,120(sp)
    80000d50:	00000993          	li	s3,0
    80000d54:	00000b93          	li	s7,0
    80000d58:	00800b13          	li	s6,8
    80000d5c:	00098a9b          	sext.w	s5,s3
    80000d60:	003a9413          	slli	s0,s5,0x3
    80000d64:	08040793          	addi	a5,s0,128
    80000d68:	00278433          	add	s0,a5,sp
    80000d6c:	f8043503          	ld	a0,-128(s0)
    80000d70:	fc043583          	ld	a1,-64(s0)
    80000d74:	003afa93          	andi	s5,s5,3
    80000d78:	248000ef          	jal	80000fc0 <__muldi3>
    80000d7c:	fc043583          	ld	a1,-64(s0)
    80000d80:	f8043c03          	ld	s8,-128(s0)
    80000d84:	00050a13          	mv	s4,a0
    80000d88:	29c000ef          	jal	80001024 <__divdi3>
    80000d8c:	00050413          	mv	s0,a0
    80000d90:	000c0593          	mv	a1,s8
    80000d94:	000a0513          	mv	a0,s4
    80000d98:	310000ef          	jal	800010a8 <__moddi3>
    80000d9c:	01350533          	add	a0,a0,s3
    80000da0:	01541433          	sll	s0,s0,s5
    80000da4:	00a44433          	xor	s0,s0,a0
    80000da8:	01444533          	xor	a0,s0,s4
    80000dac:	00198993          	addi	s3,s3,1
    80000db0:	00ab8bb3          	add	s7,s7,a0
    80000db4:	fb6994e3          	bne	s3,s6,80000d5c <main+0x3bc>
    80000db8:	16a00793          	li	a5,362
    80000dbc:	00000713          	li	a4,0
    80000dc0:	04000693          	li	a3,64
    80000dc4:	16fb9a63          	bne	s7,a5,80000f38 <main+0x598>
    80000dc8:	0007079b          	sext.w	a5,a4
    80000dcc:	00379793          	slli	a5,a5,0x3
    80000dd0:	00f487b3          	add	a5,s1,a5
    80000dd4:	00e7b023          	sd	a4,0(a5)
    80000dd8:	00170713          	addi	a4,a4,1
    80000ddc:	fed716e3          	bne	a4,a3,80000dc8 <main+0x428>
    80000de0:	00000513          	li	a0,0
    80000de4:	00000793          	li	a5,0
    80000de8:	00100813          	li	a6,1
    80000dec:	01e00893          	li	a7,30
    80000df0:	04000593          	li	a1,64
    80000df4:	01c0006f          	j	80000e10 <main+0x470>
    80000df8:	06568693          	addi	a3,a3,101
    80000dfc:	00d73023          	sd	a3,0(a4)
    80000e00:	00073703          	ld	a4,0(a4)
    80000e04:	00e50533          	add	a0,a0,a4
    80000e08:	0017879b          	addiw	a5,a5,1
    80000e0c:	04b78463          	beq	a5,a1,80000e54 <main+0x4b4>
    80000e10:	00379713          	slli	a4,a5,0x3
    80000e14:	00e48733          	add	a4,s1,a4
    80000e18:	00073683          	ld	a3,0(a4)
    80000e1c:	0037f613          	andi	a2,a5,3
    80000e20:	fc060ce3          	beqz	a2,80000df8 <main+0x458>
    80000e24:	0d060e63          	beq	a2,a6,80000f00 <main+0x560>
    80000e28:	0ed8f463          	bgeu	a7,a3,80000f10 <main+0x570>
    80000e2c:	fff7871b          	addiw	a4,a5,-1
    80000e30:	00371713          	slli	a4,a4,0x3
    80000e34:	00e48733          	add	a4,s1,a4
    80000e38:	00073603          	ld	a2,0(a4)
    80000e3c:	0017879b          	addiw	a5,a5,1
    80000e40:	00c686b3          	add	a3,a3,a2
    80000e44:	00d73023          	sd	a3,0(a4)
    80000e48:	00073703          	ld	a4,0(a4)
    80000e4c:	00e50533          	add	a0,a0,a4
    80000e50:	fcb790e3          	bne	a5,a1,80000e10 <main+0x470>
    80000e54:	000015b7          	lui	a1,0x1
    80000e58:	5d358593          	addi	a1,a1,1491 # 15d3 <STACK_SIZE-0x6a2d>
    80000e5c:	0cb51a63          	bne	a0,a1,80000f30 <main+0x590>
    80000e60:	1f04b503          	ld	a0,496(s1)
    80000e64:	07d00793          	li	a5,125
    80000e68:	0af51e63          	bne	a0,a5,80000f24 <main+0x584>
    80000e6c:	0084b783          	ld	a5,8(s1)
    80000e70:	4104b603          	ld	a2,1040(s1)
    80000e74:	80394703          	lbu	a4,-2045(s2)
    80000e78:	406006b7          	lui	a3,0x40600
    80000e7c:	00c7c7b3          	xor	a5,a5,a2
    80000e80:	00e7c7b3          	xor	a5,a5,a4
    80000e84:	00001717          	auipc	a4,0x1
    80000e88:	c4f73623          	sd	a5,-948(a4) # 80001ad0 <_ZL4sink>
    80000e8c:	06300713          	li	a4,99
    80000e90:	00000797          	auipc	a5,0x0
    80000e94:	29878793          	addi	a5,a5,664 # 80001128 <__moddi3+0x80>
    80000e98:	00468693          	addi	a3,a3,4 # 40600004 <STACK_SIZE+0x405f8004>
    80000e9c:	00178793          	addi	a5,a5,1
    80000ea0:	00e68023          	sb	a4,0(a3)
    80000ea4:	0007c703          	lbu	a4,0(a5)
    80000ea8:	fe071ae3          	bnez	a4,80000e9c <main+0x4fc>
    80000eac:	0c813083          	ld	ra,200(sp)
    80000eb0:	0c013403          	ld	s0,192(sp)
    80000eb4:	0b813483          	ld	s1,184(sp)
    80000eb8:	0b013903          	ld	s2,176(sp)
    80000ebc:	0a813983          	ld	s3,168(sp)
    80000ec0:	0a013a03          	ld	s4,160(sp)
    80000ec4:	09813a83          	ld	s5,152(sp)
    80000ec8:	09013b03          	ld	s6,144(sp)
    80000ecc:	08813b83          	ld	s7,136(sp)
    80000ed0:	08013c03          	ld	s8,128(sp)
    80000ed4:	00000513          	li	a0,0
    80000ed8:	0d010113          	addi	sp,sp,208
    80000edc:	00008067          	ret
    80000ee0:	0036871b          	addiw	a4,a3,3
    80000ee4:	00f77713          	andi	a4,a4,15
    80000ee8:	00f6f593          	andi	a1,a3,15
    80000eec:	00e79733          	sll	a4,a5,a4
    80000ef0:	00b7d5b3          	srl	a1,a5,a1
    80000ef4:	00b74733          	xor	a4,a4,a1
    80000ef8:	00e50533          	add	a0,a0,a4
    80000efc:	b51ff06f          	j	80000a4c <main+0xac>
    80000f00:	00369713          	slli	a4,a3,0x3
    80000f04:	40d70733          	sub	a4,a4,a3
    80000f08:	00e54533          	xor	a0,a0,a4
    80000f0c:	efdff06f          	j	80000e08 <main+0x468>
    80000f10:	0556c693          	xori	a3,a3,85
    80000f14:	00d50533          	add	a0,a0,a3
    80000f18:	ef1ff06f          	j	80000e08 <main+0x468>
    80000f1c:	06500613          	li	a2,101
    80000f20:	a58ff0ef          	jal	80000178 <_ZL10expect_u64yyi.part.0>
    80000f24:	25a00613          	li	a2,602
    80000f28:	07d00593          	li	a1,125
    80000f2c:	a4cff0ef          	jal	80000178 <_ZL10expect_u64yyi.part.0>
    80000f30:	25900613          	li	a2,601
    80000f34:	a44ff0ef          	jal	80000178 <_ZL10expect_u64yyi.part.0>
    80000f38:	1f500613          	li	a2,501
    80000f3c:	16a00593          	li	a1,362
    80000f40:	000b8513          	mv	a0,s7
    80000f44:	a34ff0ef          	jal	80000178 <_ZL10expect_u64yyi.part.0>
    80000f48:	19400613          	li	a2,404
    80000f4c:	00070513          	mv	a0,a4
    80000f50:	a28ff0ef          	jal	80000178 <_ZL10expect_u64yyi.part.0>
    80000f54:	19300613          	li	a2,403
    80000f58:	a20ff0ef          	jal	80000178 <_ZL10expect_u64yyi.part.0>
    80000f5c:	19200613          	li	a2,402
    80000f60:	a18ff0ef          	jal	80000178 <_ZL10expect_u64yyi.part.0>
    80000f64:	19100613          	li	a2,401
    80000f68:	a10ff0ef          	jal	80000178 <_ZL10expect_u64yyi.part.0>
    80000f6c:	12e00613          	li	a2,302
    80000f70:	a08ff0ef          	jal	80000178 <_ZL10expect_u64yyi.part.0>
    80000f74:	12d00613          	li	a2,301
    80000f78:	a00ff0ef          	jal	80000178 <_ZL10expect_u64yyi.part.0>
    80000f7c:	ffe5d5b7          	lui	a1,0xffe5d
    80000f80:	eed58593          	addi	a1,a1,-275 # ffffffffffe5ceed <_stack_top+0xffffffff7fe5340d>
    80000f84:	00f59593          	slli	a1,a1,0xf
    80000f88:	e0d58593          	addi	a1,a1,-499
    80000f8c:	00c59593          	slli	a1,a1,0xc
    80000f90:	00011537          	lui	a0,0x11
    80000f94:	b6f58593          	addi	a1,a1,-1169
    80000f98:	14550513          	addi	a0,a0,325 # 11145 <STACK_SIZE+0x9145>
    80000f9c:	00d59593          	slli	a1,a1,0xd
    80000fa0:	0ca00613          	li	a2,202
    80000fa4:	15358593          	addi	a1,a1,339
    80000fa8:	00a84533          	xor	a0,a6,a0
    80000fac:	9ccff0ef          	jal	80000178 <_ZL10expect_u64yyi.part.0>
    80000fb0:	0c900613          	li	a2,201
    80000fb4:	09000593          	li	a1,144
    80000fb8:	00048513          	mv	a0,s1
    80000fbc:	9bcff0ef          	jal	80000178 <_ZL10expect_u64yyi.part.0>

0000000080000fc0 <__muldi3>:
    80000fc0:	00050613          	mv	a2,a0
    80000fc4:	00000513          	li	a0,0
    80000fc8:	0015f693          	andi	a3,a1,1
    80000fcc:	00068463          	beqz	a3,80000fd4 <__muldi3+0x14>
    80000fd0:	00c50533          	add	a0,a0,a2
    80000fd4:	0015d593          	srli	a1,a1,0x1
    80000fd8:	00161613          	slli	a2,a2,0x1
    80000fdc:	fe0596e3          	bnez	a1,80000fc8 <__muldi3+0x8>
    80000fe0:	00008067          	ret

0000000080000fe4 <__udivsi3>:
    80000fe4:	02051513          	slli	a0,a0,0x20
    80000fe8:	02059593          	slli	a1,a1,0x20
    80000fec:	00008293          	mv	t0,ra
    80000ff0:	03c000ef          	jal	8000102c <__hidden___udivdi3>
    80000ff4:	0005051b          	sext.w	a0,a0
    80000ff8:	00028067          	jr	t0

0000000080000ffc <__umodsi3>:
    80000ffc:	02051513          	slli	a0,a0,0x20
    80001000:	02059593          	slli	a1,a1,0x20
    80001004:	02055513          	srli	a0,a0,0x20
    80001008:	0205d593          	srli	a1,a1,0x20
    8000100c:	00008293          	mv	t0,ra
    80001010:	01c000ef          	jal	8000102c <__hidden___udivdi3>
    80001014:	0005851b          	sext.w	a0,a1
    80001018:	00028067          	jr	t0

000000008000101c <__divsi3>:
    8000101c:	fff00293          	li	t0,-1
    80001020:	0a558c63          	beq	a1,t0,800010d8 <__moddi3+0x30>

0000000080001024 <__divdi3>:
    80001024:	06054063          	bltz	a0,80001084 <__umoddi3+0x10>
    80001028:	0605c663          	bltz	a1,80001094 <__umoddi3+0x20>

000000008000102c <__hidden___udivdi3>:
    8000102c:	00058613          	mv	a2,a1
    80001030:	00050593          	mv	a1,a0
    80001034:	fff00513          	li	a0,-1
    80001038:	02060c63          	beqz	a2,80001070 <__hidden___udivdi3+0x44>
    8000103c:	00100693          	li	a3,1
    80001040:	00b67a63          	bgeu	a2,a1,80001054 <__hidden___udivdi3+0x28>
    80001044:	00c05863          	blez	a2,80001054 <__hidden___udivdi3+0x28>
    80001048:	00161613          	slli	a2,a2,0x1
    8000104c:	00169693          	slli	a3,a3,0x1
    80001050:	feb66ae3          	bltu	a2,a1,80001044 <__hidden___udivdi3+0x18>
    80001054:	00000513          	li	a0,0
    80001058:	00c5e663          	bltu	a1,a2,80001064 <__hidden___udivdi3+0x38>
    8000105c:	40c585b3          	sub	a1,a1,a2
    80001060:	00d56533          	or	a0,a0,a3
    80001064:	0016d693          	srli	a3,a3,0x1
    80001068:	00165613          	srli	a2,a2,0x1
    8000106c:	fe0696e3          	bnez	a3,80001058 <__hidden___udivdi3+0x2c>
    80001070:	00008067          	ret

0000000080001074 <__umoddi3>:
    80001074:	00008293          	mv	t0,ra
    80001078:	fb5ff0ef          	jal	8000102c <__hidden___udivdi3>
    8000107c:	00058513          	mv	a0,a1
    80001080:	00028067          	jr	t0
    80001084:	40a00533          	neg	a0,a0
    80001088:	00b04863          	bgtz	a1,80001098 <__umoddi3+0x24>
    8000108c:	40b005b3          	neg	a1,a1
    80001090:	f9dff06f          	j	8000102c <__hidden___udivdi3>
    80001094:	40b005b3          	neg	a1,a1
    80001098:	00008293          	mv	t0,ra
    8000109c:	f91ff0ef          	jal	8000102c <__hidden___udivdi3>
    800010a0:	40a00533          	neg	a0,a0
    800010a4:	00028067          	jr	t0

00000000800010a8 <__moddi3>:
    800010a8:	00008293          	mv	t0,ra
    800010ac:	0005ca63          	bltz	a1,800010c0 <__moddi3+0x18>
    800010b0:	00054c63          	bltz	a0,800010c8 <__moddi3+0x20>
    800010b4:	f79ff0ef          	jal	8000102c <__hidden___udivdi3>
    800010b8:	00058513          	mv	a0,a1
    800010bc:	00028067          	jr	t0
    800010c0:	40b005b3          	neg	a1,a1
    800010c4:	fe0558e3          	bgez	a0,800010b4 <__moddi3+0xc>
    800010c8:	40a00533          	neg	a0,a0
    800010cc:	f61ff0ef          	jal	8000102c <__hidden___udivdi3>
    800010d0:	40b00533          	neg	a0,a1
    800010d4:	00028067          	jr	t0
    800010d8:	01f29293          	slli	t0,t0,0x1f
    800010dc:	f45514e3          	bne	a0,t0,80001024 <__divdi3>
    800010e0:	00008067          	ret
