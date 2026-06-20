
labtorture-extra-test.elf:     file format elf64-littleriscv


Disassembly of section .text:

0000000080000000 <_start>:
    80000000:	0000a117          	auipc	sp,0xa
    80000004:	8f010113          	addi	sp,sp,-1808 # 800098f0 <_stack_top>
    80000008:	00001297          	auipc	t0,0x1
    8000000c:	fd828293          	addi	t0,t0,-40 # 80000fe0 <_ZL5mem_a>
    80000010:	00002317          	auipc	t1,0x2
    80000014:	8d030313          	addi	t1,t1,-1840 # 800018e0 <_ZL4sink>
    80000018:	0062d863          	bge	t0,t1,80000028 <end_clear_bss>

000000008000001c <clear_bss_loop>:
    8000001c:	0002b023          	sd	zero,0(t0)
    80000020:	00828293          	addi	t0,t0,8
    80000024:	fe62cce3          	blt	t0,t1,8000001c <clear_bss_loop>

0000000080000028 <end_clear_bss>:
    80000028:	101000ef          	jal	80000928 <main>
    8000002c:	0005006b          	.word	0x0005006b

0000000080000030 <halt>:
    80000030:	0000006f          	j	80000030 <halt>

0000000080000034 <_Z5put_iIiEvT_>:
    80000034:	fe010113          	addi	sp,sp,-32
    80000038:	00810613          	addi	a2,sp,8
    8000003c:	00000693          	li	a3,0
    80000040:	00a00593          	li	a1,10
    80000044:	02b5673b          	remw	a4,a0,a1
    80000048:	00160613          	addi	a2,a2,1
    8000004c:	00068793          	mv	a5,a3
    80000050:	0016869b          	addiw	a3,a3,1
    80000054:	02b5453b          	divw	a0,a0,a1
    80000058:	0307071b          	addiw	a4,a4,48
    8000005c:	fee60fa3          	sb	a4,-1(a2)
    80000060:	fe0512e3          	bnez	a0,80000044 <_Z5put_iIiEvT_+0x10>
    80000064:	00810713          	addi	a4,sp,8
    80000068:	40600637          	lui	a2,0x40600
    8000006c:	00f707b3          	add	a5,a4,a5
    80000070:	fff70693          	addi	a3,a4,-1
    80000074:	00460613          	addi	a2,a2,4 # 40600004 <STACK_SIZE+0x405f8004>
    80000078:	0007c703          	lbu	a4,0(a5)
    8000007c:	fff78793          	addi	a5,a5,-1
    80000080:	00e60023          	sb	a4,0(a2)
    80000084:	fed79ae3          	bne	a5,a3,80000078 <_Z5put_iIiEvT_+0x44>
    80000088:	02010113          	addi	sp,sp,32
    8000008c:	00008067          	ret

0000000080000090 <_Z5put_iIxEvT_>:
    80000090:	fe010113          	addi	sp,sp,-32
    80000094:	00055a63          	bgez	a0,800000a8 <_Z5put_iIxEvT_+0x18>
    80000098:	406007b7          	lui	a5,0x40600
    8000009c:	02d00713          	li	a4,45
    800000a0:	00e78223          	sb	a4,4(a5) # 40600004 <STACK_SIZE+0x405f8004>
    800000a4:	40a00533          	neg	a0,a0
    800000a8:	00810613          	addi	a2,sp,8
    800000ac:	00000693          	li	a3,0
    800000b0:	00a00593          	li	a1,10
    800000b4:	02b56733          	rem	a4,a0,a1
    800000b8:	00160613          	addi	a2,a2,1
    800000bc:	00068793          	mv	a5,a3
    800000c0:	0016869b          	addiw	a3,a3,1
    800000c4:	02b54533          	div	a0,a0,a1
    800000c8:	0307071b          	addiw	a4,a4,48
    800000cc:	fee60fa3          	sb	a4,-1(a2)
    800000d0:	fe0512e3          	bnez	a0,800000b4 <_Z5put_iIxEvT_+0x24>
    800000d4:	00810713          	addi	a4,sp,8
    800000d8:	40600637          	lui	a2,0x40600
    800000dc:	00f707b3          	add	a5,a4,a5
    800000e0:	fff70693          	addi	a3,a4,-1
    800000e4:	00460613          	addi	a2,a2,4 # 40600004 <STACK_SIZE+0x405f8004>
    800000e8:	0007c703          	lbu	a4,0(a5)
    800000ec:	fff78793          	addi	a5,a5,-1
    800000f0:	00e60023          	sb	a4,0(a2)
    800000f4:	fed79ae3          	bne	a5,a3,800000e8 <_Z5put_iIxEvT_+0x58>
    800000f8:	02010113          	addi	sp,sp,32
    800000fc:	00008067          	ret

0000000080000100 <_ZL10expect_u64yyi.part.0>:
    80000100:	fe010113          	addi	sp,sp,-32
    80000104:	406006b7          	lui	a3,0x40600
    80000108:	00813823          	sd	s0,16(sp)
    8000010c:	00913423          	sd	s1,8(sp)
    80000110:	01213023          	sd	s2,0(sp)
    80000114:	00113c23          	sd	ra,24(sp)
    80000118:	00050913          	mv	s2,a0
    8000011c:	00058493          	mv	s1,a1
    80000120:	00060413          	mv	s0,a2
    80000124:	04600713          	li	a4,70
    80000128:	00001797          	auipc	a5,0x1
    8000012c:	dd878793          	addi	a5,a5,-552 # 80000f00 <main+0x5d8>
    80000130:	00468693          	addi	a3,a3,4 # 40600004 <STACK_SIZE+0x405f8004>
    80000134:	00178793          	addi	a5,a5,1
    80000138:	00e68023          	sb	a4,0(a3)
    8000013c:	0007c703          	lbu	a4,0(a5)
    80000140:	fe071ae3          	bnez	a4,80000134 <_ZL10expect_u64yyi.part.0+0x34>
    80000144:	00040513          	mv	a0,s0
    80000148:	eedff0ef          	jal	80000034 <_Z5put_iIiEvT_>
    8000014c:	406006b7          	lui	a3,0x40600
    80000150:	02000713          	li	a4,32
    80000154:	00001797          	auipc	a5,0x1
    80000158:	dbc78793          	addi	a5,a5,-580 # 80000f10 <main+0x5e8>
    8000015c:	00468693          	addi	a3,a3,4 # 40600004 <STACK_SIZE+0x405f8004>
    80000160:	00178793          	addi	a5,a5,1
    80000164:	00e68023          	sb	a4,0(a3)
    80000168:	0007c703          	lbu	a4,0(a5)
    8000016c:	fe071ae3          	bnez	a4,80000160 <_ZL10expect_u64yyi.part.0+0x60>
    80000170:	00090513          	mv	a0,s2
    80000174:	f1dff0ef          	jal	80000090 <_Z5put_iIxEvT_>
    80000178:	40600937          	lui	s2,0x40600
    8000017c:	02000713          	li	a4,32
    80000180:	00001797          	auipc	a5,0x1
    80000184:	d9878793          	addi	a5,a5,-616 # 80000f18 <main+0x5f0>
    80000188:	00490913          	addi	s2,s2,4 # 40600004 <STACK_SIZE+0x405f8004>
    8000018c:	00178793          	addi	a5,a5,1
    80000190:	00e90023          	sb	a4,0(s2)
    80000194:	0007c703          	lbu	a4,0(a5)
    80000198:	fe071ae3          	bnez	a4,8000018c <_ZL10expect_u64yyi.part.0+0x8c>
    8000019c:	00048513          	mv	a0,s1
    800001a0:	ef1ff0ef          	jal	80000090 <_Z5put_iIxEvT_>
    800001a4:	00a00793          	li	a5,10
    800001a8:	406004b7          	lui	s1,0x40600
    800001ac:	00f90023          	sb	a5,0(s2)
    800001b0:	04600713          	li	a4,70
    800001b4:	00001797          	auipc	a5,0x1
    800001b8:	d4c78793          	addi	a5,a5,-692 # 80000f00 <main+0x5d8>
    800001bc:	00448493          	addi	s1,s1,4 # 40600004 <STACK_SIZE+0x405f8004>
    800001c0:	00178793          	addi	a5,a5,1
    800001c4:	00e48023          	sb	a4,0(s1)
    800001c8:	0007c703          	lbu	a4,0(a5)
    800001cc:	fe071ae3          	bnez	a4,800001c0 <_ZL10expect_u64yyi.part.0+0xc0>
    800001d0:	00040513          	mv	a0,s0
    800001d4:	e61ff0ef          	jal	80000034 <_Z5put_iIiEvT_>
    800001d8:	00a00793          	li	a5,10
    800001dc:	00f48023          	sb	a5,0(s1)
    800001e0:	00001797          	auipc	a5,0x1
    800001e4:	70078793          	addi	a5,a5,1792 # 800018e0 <_ZL4sink>
    800001e8:	0087b023          	sd	s0,0(a5)
    800001ec:	0087b023          	sd	s0,0(a5)
    800001f0:	ff9ff06f          	j	800001e8 <_ZL10expect_u64yyi.part.0+0xe8>

00000000800001f4 <_ZL13fibonacci_reci>:
    800001f4:	00100793          	li	a5,1
    800001f8:	52f50263          	beq	a0,a5,8000071c <_ZL13fibonacci_reci+0x528>
    800001fc:	fff5071b          	addiw	a4,a0,-1
    80000200:	f0010113          	addi	sp,sp,-256
    80000204:	ffe77713          	andi	a4,a4,-2
    80000208:	0e813823          	sd	s0,240(sp)
    8000020c:	0f213023          	sd	s2,224(sp)
    80000210:	0d313c23          	sd	s3,216(sp)
    80000214:	0d413823          	sd	s4,208(sp)
    80000218:	0b713c23          	sd	s7,184(sp)
    8000021c:	0005079b          	sext.w	a5,a0
    80000220:	00000913          	li	s2,0
    80000224:	0e113c23          	sd	ra,248(sp)
    80000228:	00050993          	mv	s3,a0
    8000022c:	40e50bbb          	subw	s7,a0,a4
    80000230:	00100813          	li	a6,1
    80000234:	00090413          	mv	s0,s2
    80000238:	fff78a1b          	addiw	s4,a5,-1
    8000023c:	37798e63          	beq	s3,s7,800005b8 <_ZL13fibonacci_reci+0x3c4>
    80000240:	ffe7879b          	addiw	a5,a5,-2
    80000244:	ffe7f793          	andi	a5,a5,-2
    80000248:	0b813823          	sd	s8,176(sp)
    8000024c:	0b913423          	sd	s9,168(sp)
    80000250:	0ba13023          	sd	s10,160(sp)
    80000254:	0e913423          	sd	s1,232(sp)
    80000258:	0d513423          	sd	s5,200(sp)
    8000025c:	0d613023          	sd	s6,192(sp)
    80000260:	09b13c23          	sd	s11,152(sp)
    80000264:	40fa093b          	subw	s2,s4,a5
    80000268:	00000c13          	li	s8,0
    8000026c:	00040d13          	mv	s10,s0
    80000270:	000b8c93          	mv	s9,s7
    80000274:	fffa041b          	addiw	s0,s4,-1
    80000278:	000a079b          	sext.w	a5,s4
    8000027c:	45490063          	beq	s2,s4,800006bc <_ZL13fibonacci_reci+0x4c8>
    80000280:	ffe7879b          	addiw	a5,a5,-2
    80000284:	ffe7f793          	andi	a5,a5,-2
    80000288:	40f40dbb          	subw	s11,s0,a5
    8000028c:	00000a93          	li	s5,0
    80000290:	000d0b93          	mv	s7,s10
    80000294:	00090493          	mv	s1,s2
    80000298:	fff40b1b          	addiw	s6,s0,-1
    8000029c:	0004079b          	sext.w	a5,s0
    800002a0:	3e8d8863          	beq	s11,s0,80000690 <_ZL13fibonacci_reci+0x49c>
    800002a4:	ffe7879b          	addiw	a5,a5,-2
    800002a8:	ffe7f793          	andi	a5,a5,-2
    800002ac:	40fb073b          	subw	a4,s6,a5
    800002b0:	000b8613          	mv	a2,s7
    800002b4:	000d8693          	mv	a3,s11
    800002b8:	00070b93          	mv	s7,a4
    800002bc:	00000d13          	li	s10,0
    800002c0:	000a0713          	mv	a4,s4
    800002c4:	00098d93          	mv	s11,s3
    800002c8:	00040a13          	mv	s4,s0
    800002cc:	fffb041b          	addiw	s0,s6,-1
    800002d0:	000b079b          	sext.w	a5,s6
    800002d4:	396b8e63          	beq	s7,s6,80000670 <_ZL13fibonacci_reci+0x47c>
    800002d8:	ffe7879b          	addiw	a5,a5,-2
    800002dc:	ffe7f793          	andi	a5,a5,-2
    800002e0:	40f409bb          	subw	s3,s0,a5
    800002e4:	00000913          	li	s2,0
    800002e8:	00060e13          	mv	t3,a2
    800002ec:	00070313          	mv	t1,a4
    800002f0:	00068893          	mv	a7,a3
    800002f4:	000a0593          	mv	a1,s4
    800002f8:	000c0693          	mv	a3,s8
    800002fc:	000c8713          	mv	a4,s9
    80000300:	000d8613          	mv	a2,s11
    80000304:	000b8c93          	mv	s9,s7
    80000308:	000d0d93          	mv	s11,s10
    8000030c:	000a8c13          	mv	s8,s5
    80000310:	000b0d13          	mv	s10,s6
    80000314:	00090a13          	mv	s4,s2
    80000318:	00048b93          	mv	s7,s1
    8000031c:	00098b13          	mv	s6,s3
    80000320:	fff4049b          	addiw	s1,s0,-1
    80000324:	0004079b          	sext.w	a5,s0
    80000328:	308b0463          	beq	s6,s0,80000630 <_ZL13fibonacci_reci+0x43c>
    8000032c:	ffe7879b          	addiw	a5,a5,-2
    80000330:	ffe7f793          	andi	a5,a5,-2
    80000334:	40f489bb          	subw	s3,s1,a5
    80000338:	00000913          	li	s2,0
    8000033c:	00098793          	mv	a5,s3
    80000340:	fff48e9b          	addiw	t4,s1,-1
    80000344:	0004851b          	sext.w	a0,s1
    80000348:	28f48a63          	beq	s1,a5,800005dc <_ZL13fibonacci_reci+0x3e8>
    8000034c:	ffe50f1b          	addiw	t5,a0,-2
    80000350:	ffef7f13          	andi	t5,t5,-2
    80000354:	41ee8f3b          	subw	t5,t4,t5
    80000358:	ffd5029b          	addiw	t0,a0,-3
    8000035c:	ffb5051b          	addiw	a0,a0,-5
    80000360:	03e13023          	sd	t5,32(sp)
    80000364:	00000a93          	li	s5,0
    80000368:	00078393          	mv	t2,a5
    8000036c:	00050f13          	mv	t5,a0
    80000370:	02013783          	ld	a5,32(sp)
    80000374:	fffe899b          	addiw	s3,t4,-1
    80000378:	26fe8863          	beq	t4,a5,800005e8 <_ZL13fibonacci_reci+0x3f4>
    8000037c:	ffe2f513          	andi	a0,t0,-2
    80000380:	40a987bb          	subw	a5,s3,a0
    80000384:	00f13023          	sd	a5,0(sp)
    80000388:	01c13423          	sd	t3,8(sp)
    8000038c:	00613823          	sd	t1,16(sp)
    80000390:	00d13c23          	sd	a3,24(sp)
    80000394:	000a8313          	mv	t1,s5
    80000398:	000c8693          	mv	a3,s9
    8000039c:	000a0a93          	mv	s5,s4
    800003a0:	000b8c93          	mv	s9,s7
    800003a4:	000b0e13          	mv	t3,s6
    800003a8:	000f0793          	mv	a5,t5
    800003ac:	00000f93          	li	t6,0
    800003b0:	00090b93          	mv	s7,s2
    800003b4:	00040a13          	mv	s4,s0
    800003b8:	00048b13          	mv	s6,s1
    800003bc:	00013503          	ld	a0,0(sp)
    800003c0:	0009841b          	sext.w	s0,s3
    800003c4:	22a98a63          	beq	s3,a0,800005f8 <_ZL13fibonacci_reci+0x404>
    800003c8:	ffc4049b          	addiw	s1,s0,-4
    800003cc:	ffe7f513          	andi	a0,a5,-2
    800003d0:	ffe4041b          	addiw	s0,s0,-2
    800003d4:	40a484bb          	subw	s1,s1,a0
    800003d8:	00000913          	li	s2,0
    800003dc:	00040513          	mv	a0,s0
    800003e0:	08c13423          	sd	a2,136(sp)
    800003e4:	08e13023          	sd	a4,128(sp)
    800003e8:	06f13c23          	sd	a5,120(sp)
    800003ec:	06513823          	sd	t0,112(sp)
    800003f0:	07e13423          	sd	t5,104(sp)
    800003f4:	06713023          	sd	t2,96(sp)
    800003f8:	05c13c23          	sd	t3,88(sp)
    800003fc:	05f13823          	sd	t6,80(sp)
    80000400:	04613423          	sd	t1,72(sp)
    80000404:	05d13023          	sd	t4,64(sp)
    80000408:	02d13c23          	sd	a3,56(sp)
    8000040c:	02b13823          	sd	a1,48(sp)
    80000410:	03113423          	sd	a7,40(sp)
    80000414:	ffe4041b          	addiw	s0,s0,-2
    80000418:	dddff0ef          	jal	800001f4 <_ZL13fibonacci_reci>
    8000041c:	02813883          	ld	a7,40(sp)
    80000420:	03013583          	ld	a1,48(sp)
    80000424:	03813683          	ld	a3,56(sp)
    80000428:	04013e83          	ld	t4,64(sp)
    8000042c:	04813303          	ld	t1,72(sp)
    80000430:	05013f83          	ld	t6,80(sp)
    80000434:	05813e03          	ld	t3,88(sp)
    80000438:	06013383          	ld	t2,96(sp)
    8000043c:	06813f03          	ld	t5,104(sp)
    80000440:	07013283          	ld	t0,112(sp)
    80000444:	07813783          	ld	a5,120(sp)
    80000448:	08013703          	ld	a4,128(sp)
    8000044c:	08813603          	ld	a2,136(sp)
    80000450:	00a90933          	add	s2,s2,a0
    80000454:	00100813          	li	a6,1
    80000458:	f88492e3          	bne	s1,s0,800003dc <_ZL13fibonacci_reci+0x1e8>
    8000045c:	0017f513          	andi	a0,a5,1
    80000460:	01f50533          	add	a0,a0,t6
    80000464:	ffe9899b          	addiw	s3,s3,-2
    80000468:	01250fb3          	add	t6,a0,s2
    8000046c:	ffe7879b          	addiw	a5,a5,-2
    80000470:	f50996e3          	bne	s3,a6,800003bc <_ZL13fibonacci_reci+0x1c8>
    80000474:	000a0413          	mv	s0,s4
    80000478:	000b0493          	mv	s1,s6
    8000047c:	000a8a13          	mv	s4,s5
    80000480:	000b8913          	mv	s2,s7
    80000484:	00030a93          	mv	s5,t1
    80000488:	000c8b93          	mv	s7,s9
    8000048c:	000e0b13          	mv	s6,t3
    80000490:	00068c93          	mv	s9,a3
    80000494:	01013303          	ld	t1,16(sp)
    80000498:	01813683          	ld	a3,24(sp)
    8000049c:	00813e03          	ld	t3,8(sp)
    800004a0:	00100513          	li	a0,1
    800004a4:	00af8533          	add	a0,t6,a0
    800004a8:	ffee8e9b          	addiw	t4,t4,-2
    800004ac:	00aa8ab3          	add	s5,s5,a0
    800004b0:	ffe2829b          	addiw	t0,t0,-2
    800004b4:	ffef0f1b          	addiw	t5,t5,-2
    800004b8:	eb0e9ce3          	bne	t4,a6,80000370 <_ZL13fibonacci_reci+0x17c>
    800004bc:	00038793          	mv	a5,t2
    800004c0:	00100513          	li	a0,1
    800004c4:	00aa8533          	add	a0,s5,a0
    800004c8:	ffe4849b          	addiw	s1,s1,-2
    800004cc:	00a90933          	add	s2,s2,a0
    800004d0:	e70498e3          	bne	s1,a6,80000340 <_ZL13fibonacci_reci+0x14c>
    800004d4:	00100793          	li	a5,1
    800004d8:	00f907b3          	add	a5,s2,a5
    800004dc:	ffe4041b          	addiw	s0,s0,-2
    800004e0:	00fa0a33          	add	s4,s4,a5
    800004e4:	e3041ee3          	bne	s0,a6,80000320 <_ZL13fibonacci_reci+0x12c>
    800004e8:	000c0a93          	mv	s5,s8
    800004ec:	000d0b13          	mv	s6,s10
    800004f0:	00068c13          	mv	s8,a3
    800004f4:	000d8d13          	mv	s10,s11
    800004f8:	000a0913          	mv	s2,s4
    800004fc:	000b8493          	mv	s1,s7
    80000500:	00060d93          	mv	s11,a2
    80000504:	000c8b93          	mv	s7,s9
    80000508:	00088693          	mv	a3,a7
    8000050c:	00070c93          	mv	s9,a4
    80000510:	00058a13          	mv	s4,a1
    80000514:	00030713          	mv	a4,t1
    80000518:	000e0613          	mv	a2,t3
    8000051c:	00100793          	li	a5,1
    80000520:	00f907b3          	add	a5,s2,a5
    80000524:	ffeb0b1b          	addiw	s6,s6,-2
    80000528:	00fd0d33          	add	s10,s10,a5
    8000052c:	db0b10e3          	bne	s6,a6,800002cc <_ZL13fibonacci_reci+0xd8>
    80000530:	000a0413          	mv	s0,s4
    80000534:	000d8993          	mv	s3,s11
    80000538:	00060b93          	mv	s7,a2
    8000053c:	00070a13          	mv	s4,a4
    80000540:	00068d93          	mv	s11,a3
    80000544:	00100793          	li	a5,1
    80000548:	00fd07b3          	add	a5,s10,a5
    8000054c:	ffe4041b          	addiw	s0,s0,-2
    80000550:	00fa8ab3          	add	s5,s5,a5
    80000554:	d50412e3          	bne	s0,a6,80000298 <_ZL13fibonacci_reci+0xa4>
    80000558:	00100793          	li	a5,1
    8000055c:	00fa87b3          	add	a5,s5,a5
    80000560:	ffea0a1b          	addiw	s4,s4,-2
    80000564:	000b8d13          	mv	s10,s7
    80000568:	00048913          	mv	s2,s1
    8000056c:	00fc0c33          	add	s8,s8,a5
    80000570:	d10a12e3          	bne	s4,a6,80000274 <_ZL13fibonacci_reci+0x80>
    80000574:	00100793          	li	a5,1
    80000578:	000d0413          	mv	s0,s10
    8000057c:	00fc07b3          	add	a5,s8,a5
    80000580:	ffe9899b          	addiw	s3,s3,-2
    80000584:	000c8b93          	mv	s7,s9
    80000588:	00f40433          	add	s0,s0,a5
    8000058c:	15098863          	beq	s3,a6,800006dc <_ZL13fibonacci_reci+0x4e8>
    80000590:	0009879b          	sext.w	a5,s3
    80000594:	0e813483          	ld	s1,232(sp)
    80000598:	0c813a83          	ld	s5,200(sp)
    8000059c:	0c013b03          	ld	s6,192(sp)
    800005a0:	0b013c03          	ld	s8,176(sp)
    800005a4:	0a813c83          	ld	s9,168(sp)
    800005a8:	0a013d03          	ld	s10,160(sp)
    800005ac:	09813d83          	ld	s11,152(sp)
    800005b0:	fff78a1b          	addiw	s4,a5,-1
    800005b4:	c97996e3          	bne	s3,s7,80000240 <_ZL13fibonacci_reci+0x4c>
    800005b8:	0f813083          	ld	ra,248(sp)
    800005bc:	00140513          	addi	a0,s0,1
    800005c0:	0f013403          	ld	s0,240(sp)
    800005c4:	0e013903          	ld	s2,224(sp)
    800005c8:	0d813983          	ld	s3,216(sp)
    800005cc:	0d013a03          	ld	s4,208(sp)
    800005d0:	0b813b83          	ld	s7,184(sp)
    800005d4:	10010113          	addi	sp,sp,256
    800005d8:	00008067          	ret
    800005dc:	00190913          	addi	s2,s2,1
    800005e0:	00000793          	li	a5,0
    800005e4:	ef5ff06f          	j	800004d8 <_ZL13fibonacci_reci+0x2e4>
    800005e8:	00038793          	mv	a5,t2
    800005ec:	001a8a93          	addi	s5,s5,1
    800005f0:	00000513          	li	a0,0
    800005f4:	ed1ff06f          	j	800004c4 <_ZL13fibonacci_reci+0x2d0>
    800005f8:	000a0413          	mv	s0,s4
    800005fc:	000b0493          	mv	s1,s6
    80000600:	000a8a13          	mv	s4,s5
    80000604:	000b8913          	mv	s2,s7
    80000608:	00030a93          	mv	s5,t1
    8000060c:	000c8b93          	mv	s7,s9
    80000610:	000e0b13          	mv	s6,t3
    80000614:	00068c93          	mv	s9,a3
    80000618:	01013303          	ld	t1,16(sp)
    8000061c:	01813683          	ld	a3,24(sp)
    80000620:	00813e03          	ld	t3,8(sp)
    80000624:	001f8f93          	addi	t6,t6,1
    80000628:	00000513          	li	a0,0
    8000062c:	e79ff06f          	j	800004a4 <_ZL13fibonacci_reci+0x2b0>
    80000630:	000a0913          	mv	s2,s4
    80000634:	000c0a93          	mv	s5,s8
    80000638:	000d0b13          	mv	s6,s10
    8000063c:	00068c13          	mv	s8,a3
    80000640:	000d8d13          	mv	s10,s11
    80000644:	000b8493          	mv	s1,s7
    80000648:	00060d93          	mv	s11,a2
    8000064c:	000c8b93          	mv	s7,s9
    80000650:	00088693          	mv	a3,a7
    80000654:	00070c93          	mv	s9,a4
    80000658:	00058a13          	mv	s4,a1
    8000065c:	00030713          	mv	a4,t1
    80000660:	000e0613          	mv	a2,t3
    80000664:	00190913          	addi	s2,s2,1
    80000668:	00000793          	li	a5,0
    8000066c:	eb5ff06f          	j	80000520 <_ZL13fibonacci_reci+0x32c>
    80000670:	000a0413          	mv	s0,s4
    80000674:	000d8993          	mv	s3,s11
    80000678:	00060b93          	mv	s7,a2
    8000067c:	00070a13          	mv	s4,a4
    80000680:	00068d93          	mv	s11,a3
    80000684:	001d0d13          	addi	s10,s10,1
    80000688:	00000793          	li	a5,0
    8000068c:	ebdff06f          	j	80000548 <_ZL13fibonacci_reci+0x354>
    80000690:	001a8a93          	addi	s5,s5,1
    80000694:	00000793          	li	a5,0
    80000698:	00fa87b3          	add	a5,s5,a5
    8000069c:	ffea0a1b          	addiw	s4,s4,-2
    800006a0:	000b8d13          	mv	s10,s7
    800006a4:	00048913          	mv	s2,s1
    800006a8:	00fc0c33          	add	s8,s8,a5
    800006ac:	ed0a04e3          	beq	s4,a6,80000574 <_ZL13fibonacci_reci+0x380>
    800006b0:	fffa041b          	addiw	s0,s4,-1
    800006b4:	000a079b          	sext.w	a5,s4
    800006b8:	bd4914e3          	bne	s2,s4,80000280 <_ZL13fibonacci_reci+0x8c>
    800006bc:	001c0c13          	addi	s8,s8,1
    800006c0:	00000793          	li	a5,0
    800006c4:	000d0413          	mv	s0,s10
    800006c8:	00fc07b3          	add	a5,s8,a5
    800006cc:	ffe9899b          	addiw	s3,s3,-2
    800006d0:	000c8b93          	mv	s7,s9
    800006d4:	00f40433          	add	s0,s0,a5
    800006d8:	eb099ce3          	bne	s3,a6,80000590 <_ZL13fibonacci_reci+0x39c>
    800006dc:	0f813083          	ld	ra,248(sp)
    800006e0:	00140513          	addi	a0,s0,1
    800006e4:	0f013403          	ld	s0,240(sp)
    800006e8:	0e813483          	ld	s1,232(sp)
    800006ec:	0c813a83          	ld	s5,200(sp)
    800006f0:	0c013b03          	ld	s6,192(sp)
    800006f4:	0b013c03          	ld	s8,176(sp)
    800006f8:	0a813c83          	ld	s9,168(sp)
    800006fc:	0a013d03          	ld	s10,160(sp)
    80000700:	09813d83          	ld	s11,152(sp)
    80000704:	0e013903          	ld	s2,224(sp)
    80000708:	0d813983          	ld	s3,216(sp)
    8000070c:	0d013a03          	ld	s4,208(sp)
    80000710:	0b813b83          	ld	s7,184(sp)
    80000714:	10010113          	addi	sp,sp,256
    80000718:	00008067          	ret
    8000071c:	00100513          	li	a0,1
    80000720:	00008067          	ret

0000000080000724 <_ZL8mix_callyyi>:
    80000724:	fa010113          	addi	sp,sp,-96
    80000728:	05213023          	sd	s2,64(sp)
    8000072c:	03313c23          	sd	s3,56(sp)
    80000730:	04113c23          	sd	ra,88(sp)
    80000734:	00050913          	mv	s2,a0
    80000738:	00058993          	mv	s3,a1
    8000073c:	04061063          	bnez	a2,8000077c <_ZL8mix_callyyi+0x58>
    80000740:	fff3c7b7          	lui	a5,0xfff3c
    80000744:	6ef78793          	addi	a5,a5,1775 # fffffffffff3c6ef <_stack_top+0xffffffff7ff32dff>
    80000748:	00c79793          	slli	a5,a5,0xc
    8000074c:	37378793          	addi	a5,a5,883
    80000750:	01079793          	slli	a5,a5,0x10
    80000754:	e9578793          	addi	a5,a5,-363
    80000758:	05813083          	ld	ra,88(sp)
    8000075c:	00f79793          	slli	a5,a5,0xf
    80000760:	c1578793          	addi	a5,a5,-1003
    80000764:	00f587b3          	add	a5,a1,a5
    80000768:	04013903          	ld	s2,64(sp)
    8000076c:	03813983          	ld	s3,56(sp)
    80000770:	00a7c533          	xor	a0,a5,a0
    80000774:	06010113          	addi	sp,sp,96
    80000778:	00008067          	ret
    8000077c:	0046159b          	slliw	a1,a2,0x4
    80000780:	04913423          	sd	s1,72(sp)
    80000784:	03413823          	sd	s4,48(sp)
    80000788:	03513423          	sd	s5,40(sp)
    8000078c:	00c58a3b          	addw	s4,a1,a2
    80000790:	01713c23          	sd	s7,24(sp)
    80000794:	fff60b9b          	addiw	s7,a2,-1
    80000798:	000a0593          	mv	a1,s4
    8000079c:	00060493          	mv	s1,a2
    800007a0:	01360ab3          	add	s5,a2,s3
    800007a4:	00aa4a33          	xor	s4,s4,a0
    800007a8:	060b9863          	bnez	s7,80000818 <_ZL8mix_callyyi+0xf4>
    800007ac:	fff3c7b7          	lui	a5,0xfff3c
    800007b0:	6ef78793          	addi	a5,a5,1775 # fffffffffff3c6ef <_stack_top+0xffffffff7ff32dff>
    800007b4:	00c79793          	slli	a5,a5,0xc
    800007b8:	37378793          	addi	a5,a5,883
    800007bc:	01079793          	slli	a5,a5,0x10
    800007c0:	e9578793          	addi	a5,a5,-363
    800007c4:	00f79793          	slli	a5,a5,0xf
    800007c8:	c1578793          	addi	a5,a5,-1003
    800007cc:	00fa07b3          	add	a5,s4,a5
    800007d0:	0157c733          	xor	a4,a5,s5
    800007d4:	00199793          	slli	a5,s3,0x1
    800007d8:	013785b3          	add	a1,a5,s3
    800007dc:	05813083          	ld	ra,88(sp)
    800007e0:	00958633          	add	a2,a1,s1
    800007e4:	01264533          	xor	a0,a2,s2
    800007e8:	00371793          	slli	a5,a4,0x3
    800007ec:	00f54533          	xor	a0,a0,a5
    800007f0:	00575713          	srli	a4,a4,0x5
    800007f4:	04813483          	ld	s1,72(sp)
    800007f8:	03013a03          	ld	s4,48(sp)
    800007fc:	02813a83          	ld	s5,40(sp)
    80000800:	01813b83          	ld	s7,24(sp)
    80000804:	04013903          	ld	s2,64(sp)
    80000808:	03813983          	ld	s3,56(sp)
    8000080c:	00e54533          	xor	a0,a0,a4
    80000810:	06010113          	addi	sp,sp,96
    80000814:	00008067          	ret
    80000818:	03613023          	sd	s6,32(sp)
    8000081c:	ffe6079b          	addiw	a5,a2,-2
    80000820:	fef58b1b          	addiw	s6,a1,-17
    80000824:	014b8bb3          	add	s7,s7,s4
    80000828:	015b4b33          	xor	s6,s6,s5
    8000082c:	04079863          	bnez	a5,8000087c <_ZL8mix_callyyi+0x158>
    80000830:	fff3c7b7          	lui	a5,0xfff3c
    80000834:	6ef78793          	addi	a5,a5,1775 # fffffffffff3c6ef <_stack_top+0xffffffff7ff32dff>
    80000838:	00c79793          	slli	a5,a5,0xc
    8000083c:	37378793          	addi	a5,a5,883
    80000840:	01079793          	slli	a5,a5,0x10
    80000844:	e9578793          	addi	a5,a5,-363
    80000848:	00f79793          	slli	a5,a5,0xf
    8000084c:	c1578793          	addi	a5,a5,-1003
    80000850:	00fb0733          	add	a4,s6,a5
    80000854:	01774733          	xor	a4,a4,s7
    80000858:	001a1793          	slli	a5,s4,0x1
    8000085c:	017787b3          	add	a5,a5,s7
    80000860:	00371693          	slli	a3,a4,0x3
    80000864:	0157c7b3          	xor	a5,a5,s5
    80000868:	00d7c7b3          	xor	a5,a5,a3
    8000086c:	00575713          	srli	a4,a4,0x5
    80000870:	02013b03          	ld	s6,32(sp)
    80000874:	00e7c733          	xor	a4,a5,a4
    80000878:	f5dff06f          	j	800007d4 <_ZL8mix_callyyi+0xb0>
    8000087c:	04813823          	sd	s0,80(sp)
    80000880:	01813823          	sd	s8,16(sp)
    80000884:	fde5841b          	addiw	s0,a1,-34
    80000888:	ffd6051b          	addiw	a0,a2,-3
    8000088c:	01678c33          	add	s8,a5,s6
    80000890:	01744433          	xor	s0,s0,s7
    80000894:	04051a63          	bnez	a0,800008e8 <_ZL8mix_callyyi+0x1c4>
    80000898:	fff3c7b7          	lui	a5,0xfff3c
    8000089c:	6ef78793          	addi	a5,a5,1775 # fffffffffff3c6ef <_stack_top+0xffffffff7ff32dff>
    800008a0:	00c79793          	slli	a5,a5,0xc
    800008a4:	37378793          	addi	a5,a5,883
    800008a8:	01079793          	slli	a5,a5,0x10
    800008ac:	e9578793          	addi	a5,a5,-363
    800008b0:	00f79793          	slli	a5,a5,0xf
    800008b4:	c1578793          	addi	a5,a5,-1003
    800008b8:	00f40733          	add	a4,s0,a5
    800008bc:	01874733          	xor	a4,a4,s8
    800008c0:	001b1793          	slli	a5,s6,0x1
    800008c4:	018787b3          	add	a5,a5,s8
    800008c8:	00371693          	slli	a3,a4,0x3
    800008cc:	0177c7b3          	xor	a5,a5,s7
    800008d0:	00d7c7b3          	xor	a5,a5,a3
    800008d4:	00575713          	srli	a4,a4,0x5
    800008d8:	05013403          	ld	s0,80(sp)
    800008dc:	01013c03          	ld	s8,16(sp)
    800008e0:	00e7c733          	xor	a4,a5,a4
    800008e4:	f75ff06f          	j	80000858 <_ZL8mix_callyyi+0x134>
    800008e8:	01913423          	sd	s9,8(sp)
    800008ec:	fcd5859b          	addiw	a1,a1,-51
    800008f0:	00850cb3          	add	s9,a0,s0
    800008f4:	000c8513          	mv	a0,s9
    800008f8:	ffc6061b          	addiw	a2,a2,-4
    800008fc:	0185c5b3          	xor	a1,a1,s8
    80000900:	e25ff0ef          	jal	80000724 <_ZL8mix_callyyi>
    80000904:	00141413          	slli	s0,s0,0x1
    80000908:	01940733          	add	a4,s0,s9
    8000090c:	00351793          	slli	a5,a0,0x3
    80000910:	01874733          	xor	a4,a4,s8
    80000914:	00f74733          	xor	a4,a4,a5
    80000918:	00555513          	srli	a0,a0,0x5
    8000091c:	00813c83          	ld	s9,8(sp)
    80000920:	00a74733          	xor	a4,a4,a0
    80000924:	f9dff06f          	j	800008c0 <_ZL8mix_callyyi+0x19c>

0000000080000928 <main>:
    80000928:	f6010113          	addi	sp,sp,-160
    8000092c:	40600737          	lui	a4,0x40600
    80000930:	08813823          	sd	s0,144(sp)
    80000934:	08113c23          	sd	ra,152(sp)
    80000938:	08913423          	sd	s1,136(sp)
    8000093c:	06300413          	li	s0,99
    80000940:	00000797          	auipc	a5,0x0
    80000944:	5e078793          	addi	a5,a5,1504 # 80000f20 <main+0x5f8>
    80000948:	00470713          	addi	a4,a4,4 # 40600004 <STACK_SIZE+0x405f8004>
    8000094c:	00178793          	addi	a5,a5,1
    80000950:	00870023          	sb	s0,0(a4)
    80000954:	0007c403          	lbu	s0,0(a5)
    80000958:	fe041ae3          	bnez	s0,8000094c <main+0x24>
    8000095c:	002477b7          	lui	a5,0x247
    80000960:	011118b7          	lui	a7,0x1111
    80000964:	8ad78793          	addi	a5,a5,-1875 # 2468ad <STACK_SIZE+0x23e8ad>
    80000968:	11188893          	addi	a7,a7,273 # 1111111 <STACK_SIZE+0x1109111>
    8000096c:	00e79793          	slli	a5,a5,0xe
    80000970:	00c89893          	slli	a7,a7,0xc
    80000974:	c4d78793          	addi	a5,a5,-947
    80000978:	11188893          	addi	a7,a7,273
    8000097c:	00c79793          	slli	a5,a5,0xc
    80000980:	00c89893          	slli	a7,a7,0xc
    80000984:	5e778793          	addi	a5,a5,1511
    80000988:	11188893          	addi	a7,a7,273
    8000098c:	00d79793          	slli	a5,a5,0xd
    80000990:	00c89893          	slli	a7,a7,0xc
    80000994:	00000613          	li	a2,0
    80000998:	00000693          	li	a3,0
    8000099c:	00000513          	li	a0,0
    800009a0:	ef078793          	addi	a5,a5,-272
    800009a4:	11188893          	addi	a7,a7,273
    800009a8:	06000813          	li	a6,96
    800009ac:	0180006f          	j	800009c4 <main+0x9c>
    800009b0:	0117c733          	xor	a4,a5,a7
    800009b4:	00e50533          	add	a0,a0,a4
    800009b8:	00168693          	addi	a3,a3,1
    800009bc:	00d60613          	addi	a2,a2,13
    800009c0:	05068263          	beq	a3,a6,80000a04 <main+0xdc>
    800009c4:	00d78733          	add	a4,a5,a3
    800009c8:	00d71793          	slli	a5,a4,0xd
    800009cc:	00e7c7b3          	xor	a5,a5,a4
    800009d0:	0077d713          	srli	a4,a5,0x7
    800009d4:	00e7c7b3          	xor	a5,a5,a4
    800009d8:	01179713          	slli	a4,a5,0x11
    800009dc:	0077f593          	andi	a1,a5,7
    800009e0:	00e7c7b3          	xor	a5,a5,a4
    800009e4:	fc0586e3          	beqz	a1,800009b0 <main+0x88>
    800009e8:	0047f713          	andi	a4,a5,4
    800009ec:	42071a63          	bnez	a4,80000e20 <main+0x4f8>
    800009f0:	00f60733          	add	a4,a2,a5
    800009f4:	00168693          	addi	a3,a3,1
    800009f8:	00e54533          	xor	a0,a0,a4
    800009fc:	00d60613          	addi	a2,a2,13
    80000a00:	fd0692e3          	bne	a3,a6,800009c4 <main+0x9c>
    80000a04:	ff91e5b7          	lui	a1,0xff91e
    80000a08:	27f58593          	addi	a1,a1,639 # ffffffffff91e27f <_stack_top+0xffffffff7f91498f>
    80000a0c:	00c59593          	slli	a1,a1,0xc
    80000a10:	28358593          	addi	a1,a1,643
    80000a14:	00e59593          	slli	a1,a1,0xe
    80000a18:	66d58593          	addi	a1,a1,1645
    80000a1c:	00e59593          	slli	a1,a1,0xe
    80000a20:	62c58593          	addi	a1,a1,1580
    80000a24:	42b51c63          	bne	a0,a1,80000e5c <main+0x534>
    80000a28:	00c00513          	li	a0,12
    80000a2c:	fc8ff0ef          	jal	800001f4 <_ZL13fibonacci_reci>
    80000a30:	00050493          	mv	s1,a0
    80000a34:	000055b7          	lui	a1,0x5
    80000a38:	00001537          	lui	a0,0x1
    80000a3c:	00700613          	li	a2,7
    80000a40:	60958593          	addi	a1,a1,1545 # 5609 <STACK_SIZE-0x29f7>
    80000a44:	2b550513          	addi	a0,a0,693 # 12b5 <STACK_SIZE-0x6d4b>
    80000a48:	cddff0ef          	jal	80000724 <_ZL8mix_callyyi>
    80000a4c:	00555713          	srli	a4,a0,0x5
    80000a50:	00351793          	slli	a5,a0,0x3
    80000a54:	000076b7          	lui	a3,0x7
    80000a58:	00e7c7b3          	xor	a5,a5,a4
    80000a5c:	e8e68693          	addi	a3,a3,-370 # 6e8e <STACK_SIZE-0x1172>
    80000a60:	00d7c7b3          	xor	a5,a5,a3
    80000a64:	00379813          	slli	a6,a5,0x3
    80000a68:	09000713          	li	a4,144
    80000a6c:	0057d793          	srli	a5,a5,0x5
    80000a70:	00f84833          	xor	a6,a6,a5
    80000a74:	46e49c63          	bne	s1,a4,80000eec <main+0x5c4>
    80000a78:	ffe5d7b7          	lui	a5,0xffe5d
    80000a7c:	eed78793          	addi	a5,a5,-275 # ffffffffffe5ceed <_stack_top+0xffffffff7fe535fd>
    80000a80:	01079793          	slli	a5,a5,0x10
    80000a84:	c1978793          	addi	a5,a5,-999
    80000a88:	00c79793          	slli	a5,a5,0xc
    80000a8c:	6cf78793          	addi	a5,a5,1743
    80000a90:	00c79793          	slli	a5,a5,0xc
    80000a94:	00100693          	li	a3,1
    80000a98:	03c69693          	slli	a3,a3,0x3c
    80000a9c:	01678793          	addi	a5,a5,22
    80000aa0:	00068713          	mv	a4,a3
    80000aa4:	00000617          	auipc	a2,0x0
    80000aa8:	53c60613          	addi	a2,a2,1340 # 80000fe0 <_ZL5mem_a>
    80000aac:	08068693          	addi	a3,a3,128
    80000ab0:	40f81463          	bne	a6,a5,80000eb8 <main+0x590>
    80000ab4:	0007079b          	sext.w	a5,a4
    80000ab8:	00379793          	slli	a5,a5,0x3
    80000abc:	00f607b3          	add	a5,a2,a5
    80000ac0:	00e7b023          	sd	a4,0(a5)
    80000ac4:	4007b023          	sd	zero,1024(a5)
    80000ac8:	00170713          	addi	a4,a4,1
    80000acc:	fed714e3          	bne	a4,a3,80000ab4 <main+0x18c>
    80000ad0:	00500513          	li	a0,5
    80000ad4:	00100693          	li	a3,1
    80000ad8:	06000893          	li	a7,96
    80000adc:	fff6879b          	addiw	a5,a3,-1
    80000ae0:	00379793          	slli	a5,a5,0x3
    80000ae4:	00f607b3          	add	a5,a2,a5
    80000ae8:	0007b583          	ld	a1,0(a5)
    80000aec:	00369713          	slli	a4,a3,0x3
    80000af0:	00e60733          	add	a4,a2,a4
    80000af4:	00a585b3          	add	a1,a1,a0
    80000af8:	00b73023          	sd	a1,0(a4)
    80000afc:	00073583          	ld	a1,0(a4)
    80000b00:	0007b803          	ld	a6,0(a5)
    80000b04:	0016869b          	addiw	a3,a3,1
    80000b08:	00550513          	addi	a0,a0,5
    80000b0c:	0105c5b3          	xor	a1,a1,a6
    80000b10:	40b7b023          	sd	a1,1024(a5)
    80000b14:	4007b583          	ld	a1,1024(a5)
    80000b18:	0007b783          	ld	a5,0(a5)
    80000b1c:	00f587b3          	add	a5,a1,a5
    80000b20:	40f73023          	sd	a5,1024(a4)
    80000b24:	fb169ce3          	bne	a3,a7,80000adc <main+0x1b4>
    80000b28:	00100593          	li	a1,1
    80000b2c:	03859593          	slli	a1,a1,0x38
    80000b30:	2f863503          	ld	a0,760(a2)
    80000b34:	59158593          	addi	a1,a1,1425
    80000b38:	00459593          	slli	a1,a1,0x4
    80000b3c:	36b51a63          	bne	a0,a1,80000eb0 <main+0x588>
    80000b40:	00100593          	li	a1,1
    80000b44:	02f59593          	slli	a1,a1,0x2f
    80000b48:	00358593          	addi	a1,a1,3
    80000b4c:	6f863503          	ld	a0,1784(a2)
    80000b50:	00d59593          	slli	a1,a1,0xd
    80000b54:	55a58593          	addi	a1,a1,1370
    80000b58:	00000793          	li	a5,0
    80000b5c:	00001817          	auipc	a6,0x1
    80000b60:	48480813          	addi	a6,a6,1156 # 80001fe0 <_stack_bottom+0x6f0>
    80000b64:	10000893          	li	a7,256
    80000b68:	34b51063          	bne	a0,a1,80000ea8 <main+0x580>
    80000b6c:	00f44733          	xor	a4,s0,a5
    80000b70:	00f806b3          	add	a3,a6,a5
    80000b74:	0ff77713          	zext.b	a4,a4
    80000b78:	00d4041b          	addiw	s0,s0,13
    80000b7c:	80e68023          	sb	a4,-2048(a3)
    80000b80:	0017879b          	addiw	a5,a5,1
    80000b84:	0ff47413          	zext.b	s0,s0
    80000b88:	ff1792e3          	bne	a5,a7,80000b6c <main+0x244>
    80000b8c:	ffffb737          	lui	a4,0xffffb
    80000b90:	bcd70713          	addi	a4,a4,-1075 # ffffffffffffabcd <_stack_top+0xffffffff7fff12dd>
    80000b94:	1357a7b7          	lui	a5,0x1357a
    80000b98:	82e81323          	sh	a4,-2010(a6)
    80000b9c:	bdf78793          	addi	a5,a5,-1057 # 13579bdf <STACK_SIZE+0x13571bdf>
    80000ba0:	84f82a23          	sw	a5,-1964(a6)
    80000ba4:	00000797          	auipc	a5,0x0
    80000ba8:	42c7b783          	ld	a5,1068(a5) # 80000fd0 <main+0x6a8>
    80000bac:	8af83c23          	sd	a5,-1864(a6)
    80000bb0:	00000713          	li	a4,0
    80000bb4:	00000793          	li	a5,0
    80000bb8:	10000593          	li	a1,256
    80000bbc:	00f806b3          	add	a3,a6,a5
    80000bc0:	8006c683          	lbu	a3,-2048(a3)
    80000bc4:	0017879b          	addiw	a5,a5,1
    80000bc8:	00d70733          	add	a4,a4,a3
    80000bcc:	feb798e3          	bne	a5,a1,80000bbc <main+0x294>
    80000bd0:	82685783          	lhu	a5,-2010(a6)
    80000bd4:	0000b5b7          	lui	a1,0xb
    80000bd8:	bcd58593          	addi	a1,a1,-1075 # abcd <STACK_SIZE+0x2bcd>
    80000bdc:	03079513          	slli	a0,a5,0x30
    80000be0:	03055513          	srli	a0,a0,0x30
    80000be4:	2ab79e63          	bne	a5,a1,80000ea0 <main+0x578>
    80000be8:	85482503          	lw	a0,-1964(a6)
    80000bec:	1357a5b7          	lui	a1,0x1357a
    80000bf0:	bdf58593          	addi	a1,a1,-1057 # 13579bdf <STACK_SIZE+0x13571bdf>
    80000bf4:	02051513          	slli	a0,a0,0x20
    80000bf8:	02055513          	srli	a0,a0,0x20
    80000bfc:	28b51e63          	bne	a0,a1,80000e98 <main+0x570>
    80000c00:	000925b7          	lui	a1,0x92
    80000c04:	a2b58593          	addi	a1,a1,-1493 # 91a2b <STACK_SIZE+0x89a2b>
    80000c08:	00c59593          	slli	a1,a1,0xc
    80000c0c:	3c558593          	addi	a1,a1,965
    80000c10:	00d59593          	slli	a1,a1,0xd
    80000c14:	abd58593          	addi	a1,a1,-1347
    80000c18:	8b883503          	ld	a0,-1864(a6)
    80000c1c:	00c59593          	slli	a1,a1,0xc
    80000c20:	def58593          	addi	a1,a1,-529
    80000c24:	26b51663          	bne	a0,a1,80000e90 <main+0x568>
    80000c28:	000075b7          	lui	a1,0x7
    80000c2c:	36058593          	addi	a1,a1,864 # 7360 <STACK_SIZE-0xca0>
    80000c30:	24b71a63          	bne	a4,a1,80000e84 <main+0x55c>
    80000c34:	00000797          	auipc	a5,0x0
    80000c38:	31c78793          	addi	a5,a5,796 # 80000f50 <main+0x628>
    80000c3c:	0007b583          	ld	a1,0(a5)
    80000c40:	0087b683          	ld	a3,8(a5)
    80000c44:	0107b703          	ld	a4,16(a5)
    80000c48:	00b13023          	sd	a1,0(sp)
    80000c4c:	0187b583          	ld	a1,24(a5)
    80000c50:	00d13423          	sd	a3,8(sp)
    80000c54:	0207b683          	ld	a3,32(a5)
    80000c58:	00e13823          	sd	a4,16(sp)
    80000c5c:	0287b703          	ld	a4,40(a5)
    80000c60:	00b13c23          	sd	a1,24(sp)
    80000c64:	0307b583          	ld	a1,48(a5)
    80000c68:	02d13023          	sd	a3,32(sp)
    80000c6c:	0387b683          	ld	a3,56(a5)
    80000c70:	02e13423          	sd	a4,40(sp)
    80000c74:	0407b703          	ld	a4,64(a5)
    80000c78:	02b13823          	sd	a1,48(sp)
    80000c7c:	0487b583          	ld	a1,72(a5)
    80000c80:	02d13c23          	sd	a3,56(sp)
    80000c84:	0507b683          	ld	a3,80(a5)
    80000c88:	04e13023          	sd	a4,64(sp)
    80000c8c:	0587b703          	ld	a4,88(a5)
    80000c90:	04b13423          	sd	a1,72(sp)
    80000c94:	0607b583          	ld	a1,96(a5)
    80000c98:	04d13823          	sd	a3,80(sp)
    80000c9c:	0687b683          	ld	a3,104(a5)
    80000ca0:	04e13c23          	sd	a4,88(sp)
    80000ca4:	0707b703          	ld	a4,112(a5)
    80000ca8:	06b13023          	sd	a1,96(sp)
    80000cac:	0787b783          	ld	a5,120(a5)
    80000cb0:	06d13423          	sd	a3,104(sp)
    80000cb4:	06e13823          	sd	a4,112(sp)
    80000cb8:	06f13c23          	sd	a5,120(sp)
    80000cbc:	00000893          	li	a7,0
    80000cc0:	00000513          	li	a0,0
    80000cc4:	00800e93          	li	t4,8
    80000cc8:	0008831b          	sext.w	t1,a7
    80000ccc:	00331713          	slli	a4,t1,0x3
    80000cd0:	08070793          	addi	a5,a4,128
    80000cd4:	00278733          	add	a4,a5,sp
    80000cd8:	f8073683          	ld	a3,-128(a4)
    80000cdc:	fc073e03          	ld	t3,-64(a4)
    80000ce0:	fc073783          	ld	a5,-64(a4)
    80000ce4:	f8073583          	ld	a1,-128(a4)
    80000ce8:	03c68733          	mul	a4,a3,t3
    80000cec:	00337313          	andi	t1,t1,3
    80000cf0:	02f747b3          	div	a5,a4,a5
    80000cf4:	02b766b3          	rem	a3,a4,a1
    80000cf8:	006797b3          	sll	a5,a5,t1
    80000cfc:	011686b3          	add	a3,a3,a7
    80000d00:	00d7c7b3          	xor	a5,a5,a3
    80000d04:	00e7c7b3          	xor	a5,a5,a4
    80000d08:	00188893          	addi	a7,a7,1
    80000d0c:	00f50533          	add	a0,a0,a5
    80000d10:	fbd89ce3          	bne	a7,t4,80000cc8 <main+0x3a0>
    80000d14:	16a00793          	li	a5,362
    80000d18:	00000713          	li	a4,0
    80000d1c:	04000693          	li	a3,64
    80000d20:	14f51c63          	bne	a0,a5,80000e78 <main+0x550>
    80000d24:	0007079b          	sext.w	a5,a4
    80000d28:	00379793          	slli	a5,a5,0x3
    80000d2c:	00f607b3          	add	a5,a2,a5
    80000d30:	00e7b023          	sd	a4,0(a5)
    80000d34:	00170713          	addi	a4,a4,1
    80000d38:	fed716e3          	bne	a4,a3,80000d24 <main+0x3fc>
    80000d3c:	00000513          	li	a0,0
    80000d40:	00000793          	li	a5,0
    80000d44:	00100313          	li	t1,1
    80000d48:	01e00e13          	li	t3,30
    80000d4c:	04000893          	li	a7,64
    80000d50:	01c0006f          	j	80000d6c <main+0x444>
    80000d54:	06568693          	addi	a3,a3,101
    80000d58:	00d73023          	sd	a3,0(a4)
    80000d5c:	00073703          	ld	a4,0(a4)
    80000d60:	00e50533          	add	a0,a0,a4
    80000d64:	0017879b          	addiw	a5,a5,1
    80000d68:	05178463          	beq	a5,a7,80000db0 <main+0x488>
    80000d6c:	00379713          	slli	a4,a5,0x3
    80000d70:	00e60733          	add	a4,a2,a4
    80000d74:	00073683          	ld	a3,0(a4)
    80000d78:	0037f593          	andi	a1,a5,3
    80000d7c:	fc058ce3          	beqz	a1,80000d54 <main+0x42c>
    80000d80:	0c658063          	beq	a1,t1,80000e40 <main+0x518>
    80000d84:	0cde7663          	bgeu	t3,a3,80000e50 <main+0x528>
    80000d88:	fff7871b          	addiw	a4,a5,-1
    80000d8c:	00371713          	slli	a4,a4,0x3
    80000d90:	00e60733          	add	a4,a2,a4
    80000d94:	00073583          	ld	a1,0(a4)
    80000d98:	0017879b          	addiw	a5,a5,1
    80000d9c:	00b686b3          	add	a3,a3,a1
    80000da0:	00d73023          	sd	a3,0(a4)
    80000da4:	00073703          	ld	a4,0(a4)
    80000da8:	00e50533          	add	a0,a0,a4
    80000dac:	fd1790e3          	bne	a5,a7,80000d6c <main+0x444>
    80000db0:	000015b7          	lui	a1,0x1
    80000db4:	5d358593          	addi	a1,a1,1491 # 15d3 <STACK_SIZE-0x6a2d>
    80000db8:	0ab51c63          	bne	a0,a1,80000e70 <main+0x548>
    80000dbc:	1f063503          	ld	a0,496(a2)
    80000dc0:	07d00793          	li	a5,125
    80000dc4:	0af51063          	bne	a0,a5,80000e64 <main+0x53c>
    80000dc8:	00863783          	ld	a5,8(a2)
    80000dcc:	41063603          	ld	a2,1040(a2)
    80000dd0:	80384703          	lbu	a4,-2045(a6)
    80000dd4:	406006b7          	lui	a3,0x40600
    80000dd8:	00c7c7b3          	xor	a5,a5,a2
    80000ddc:	00e7c7b3          	xor	a5,a5,a4
    80000de0:	00001717          	auipc	a4,0x1
    80000de4:	b0f73023          	sd	a5,-1280(a4) # 800018e0 <_ZL4sink>
    80000de8:	06300713          	li	a4,99
    80000dec:	00000797          	auipc	a5,0x0
    80000df0:	14c78793          	addi	a5,a5,332 # 80000f38 <main+0x610>
    80000df4:	00468693          	addi	a3,a3,4 # 40600004 <STACK_SIZE+0x405f8004>
    80000df8:	00178793          	addi	a5,a5,1
    80000dfc:	00e68023          	sb	a4,0(a3)
    80000e00:	0007c703          	lbu	a4,0(a5)
    80000e04:	fe071ae3          	bnez	a4,80000df8 <main+0x4d0>
    80000e08:	09813083          	ld	ra,152(sp)
    80000e0c:	09013403          	ld	s0,144(sp)
    80000e10:	08813483          	ld	s1,136(sp)
    80000e14:	00000513          	li	a0,0
    80000e18:	0a010113          	addi	sp,sp,160
    80000e1c:	00008067          	ret
    80000e20:	0036871b          	addiw	a4,a3,3
    80000e24:	00f77713          	andi	a4,a4,15
    80000e28:	00f6f593          	andi	a1,a3,15
    80000e2c:	00e79733          	sll	a4,a5,a4
    80000e30:	00b7d5b3          	srl	a1,a5,a1
    80000e34:	00b74733          	xor	a4,a4,a1
    80000e38:	00e50533          	add	a0,a0,a4
    80000e3c:	b7dff06f          	j	800009b8 <main+0x90>
    80000e40:	00369713          	slli	a4,a3,0x3
    80000e44:	40d70733          	sub	a4,a4,a3
    80000e48:	00e54533          	xor	a0,a0,a4
    80000e4c:	f19ff06f          	j	80000d64 <main+0x43c>
    80000e50:	0556c693          	xori	a3,a3,85
    80000e54:	00d50533          	add	a0,a0,a3
    80000e58:	f0dff06f          	j	80000d64 <main+0x43c>
    80000e5c:	06500613          	li	a2,101
    80000e60:	aa0ff0ef          	jal	80000100 <_ZL10expect_u64yyi.part.0>
    80000e64:	25a00613          	li	a2,602
    80000e68:	07d00593          	li	a1,125
    80000e6c:	a94ff0ef          	jal	80000100 <_ZL10expect_u64yyi.part.0>
    80000e70:	25900613          	li	a2,601
    80000e74:	a8cff0ef          	jal	80000100 <_ZL10expect_u64yyi.part.0>
    80000e78:	1f500613          	li	a2,501
    80000e7c:	16a00593          	li	a1,362
    80000e80:	a80ff0ef          	jal	80000100 <_ZL10expect_u64yyi.part.0>
    80000e84:	19400613          	li	a2,404
    80000e88:	00070513          	mv	a0,a4
    80000e8c:	a74ff0ef          	jal	80000100 <_ZL10expect_u64yyi.part.0>
    80000e90:	19300613          	li	a2,403
    80000e94:	a6cff0ef          	jal	80000100 <_ZL10expect_u64yyi.part.0>
    80000e98:	19200613          	li	a2,402
    80000e9c:	a64ff0ef          	jal	80000100 <_ZL10expect_u64yyi.part.0>
    80000ea0:	19100613          	li	a2,401
    80000ea4:	a5cff0ef          	jal	80000100 <_ZL10expect_u64yyi.part.0>
    80000ea8:	12e00613          	li	a2,302
    80000eac:	a54ff0ef          	jal	80000100 <_ZL10expect_u64yyi.part.0>
    80000eb0:	12d00613          	li	a2,301
    80000eb4:	a4cff0ef          	jal	80000100 <_ZL10expect_u64yyi.part.0>
    80000eb8:	ffe5d5b7          	lui	a1,0xffe5d
    80000ebc:	eed58593          	addi	a1,a1,-275 # ffffffffffe5ceed <_stack_top+0xffffffff7fe535fd>
    80000ec0:	00f59593          	slli	a1,a1,0xf
    80000ec4:	e0d58593          	addi	a1,a1,-499
    80000ec8:	00c59593          	slli	a1,a1,0xc
    80000ecc:	00011537          	lui	a0,0x11
    80000ed0:	b6f58593          	addi	a1,a1,-1169
    80000ed4:	14550513          	addi	a0,a0,325 # 11145 <STACK_SIZE+0x9145>
    80000ed8:	00d59593          	slli	a1,a1,0xd
    80000edc:	0ca00613          	li	a2,202
    80000ee0:	15358593          	addi	a1,a1,339
    80000ee4:	00a84533          	xor	a0,a6,a0
    80000ee8:	a18ff0ef          	jal	80000100 <_ZL10expect_u64yyi.part.0>
    80000eec:	0c900613          	li	a2,201
    80000ef0:	09000593          	li	a1,144
    80000ef4:	00048513          	mv	a0,s1
    80000ef8:	a08ff0ef          	jal	80000100 <_ZL10expect_u64yyi.part.0>
