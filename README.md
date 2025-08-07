## Usage example

```bash
./disasm.pl -d blink_P16F57.X.production.hex
 
00000000        04C3    BCF reg 0x03 (STATUS) bits 6
00000002        04A3    BCF reg 0x03 (STATUS) bits 5
00000004        0A03   GOTO address 0x0003
00000006        0064   CLRF reg 0x04 (FSR)
00000008        04C3    BCF reg 0x03 (STATUS) bits 6
0000000A        04A3    BCF reg 0x03 (STATUS) bits 5
0000000C        0BFD   GOTO address 0x01FD
...
000003FA        04C3    BCF reg 0x03 (STATUS) bits 6
000003FC        04A3    BCF reg 0x03 (STATUS) bits 5
000003FE        0A00   GOTO address 0x0000
```


```bash
./simul.pl -d blink_P16F57.X.production.hex
```
