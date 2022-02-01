package PIC16F57;

use strict;
use warnings;

use Term::ANSIColor;

use vars qw(@ISA $VERSION $colorise);

use constant VERSION => '1.0';

our $count_op_bytes = 2;

my $colors = {
	'reg'      => 'yellow',
	'reg_name' => 'bright_blue',
	'addr'     => 'bright_red',
	'literal'  => 'magenta',
	'bit'      => 'bright_green'
};

my $ADDRS = {
	0x800 => { name => 'IDLOC0' },
	0x801 => { name => 'IDLOC1' },
	0x802 => { name => 'IDLOC2' },
	0x803 => { name => 'IDLOC3' },
	0xFFF => { name => 'CFGW', wr => sub {
			#Configuration Word decoding
			my $value = shift;
			my $decod = 'CFGW';
			my ($CP, $WDTE, $FOSC1, $FOSC0) = ((1<<3), (1<<2), (1<<1), (1<<0));

			$decod .= ' CP='.(($value&$CP)?'OFF':'ON');
			$decod .= ' WDT='.(($value&$WDTE)?'ON':'OFF');
			$decod .= ' OSC='.(($value&$FOSC1)?(($value&$FOSC0)?'RC':'HS'):(($value&$FOSC0)?'XT':'LP'));
			return $decod;
		}
	}
};

my $REG = {
	0x00 => 'INDF',
	0x01 => 'TMR0',
	0x02 => 'PCL',
	0x03 => 'STATUS',
	0x04 => 'FSR',
	0x05 => 'PORTA',
	0x06 => 'PORTB',
	0x07 => 'PORTC',
};

#first level mask 0xF00
my $MC = {
	0x000 => {
		0x000 => {
			0x000 => { name => "NOP", mask => 0xFFF, value => 0x000 },
			0x002 => { name => "OPTION", mask => 0xFFF, value => 0x002 },
			0x003 => { name => "SLEEP", mask => 0xFFF, value => 0x003 },
			0x004 => { name => "CLRWDT", mask => 0xFFF, value => 0x004 },
			0x005 => { name => "TRISA", mask => 0xFFF, value => 0x005, wr => \&tris_operation }, #kind of TRIS
			0x006 => { name => "TRISB", mask => 0xFFF, value => 0x006, wr => \&tris_operation }, #kind of TRIS
			0x007 => { name => "TRISC", mask => 0xFFF, value => 0x007, wr => \&tris_operation }, #kind of TRIS
		},

		#third level mask 0xFE0
		0x020 => { name => "MOVWF", mask => 0xFC0, value => 0x020, wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $reg = ($cmd&0x01F);
				printf("W=0x%02X\n", $self->{w});
				printf("REG=0x%02X\n", $reg);
			}
	 	},
		0x040 => { name => "CLRW", mask => 0xFC0, value => 0x040, wr => \&clear_operations  },
		0x060 => { name => "CLRF", mask => 0xFC0, value => 0x060, wr => \&clear_operations  },
		0x080 => { name => "SUBWF", mask => 0xFC0, value => 0x080, wr => \&common_operations },
		0x0C0 => { name => "DECF", mask => 0xFC0, value => 0x0C0, wr => \&common_operations }
	},
	#second level mask 0xFC0
	0x100 => {
		0x100 => { name => "IORWF", mask => 0xFC0, value => 0x100, wr => \&common_operations },
		0x140 => { name => "ANDWF", mask => 0xFC0, value => 0x140, wr => \&common_operations },
		0x180 => { name => "XORWF", mask => 0xFC0, value => 0x180, wr => \&common_operations },
		0x1C0 => { name => "ADDWF", mask => 0xFC0, value => 0x1C0, wr => \&common_operations }
	},
	0x200 => {
		0x200 => { name => "MOVF", mask => 0xFC0, value => 0x200, wr => \&common_operations },
		0x240 => { name => "COMF", mask => 0xFC0, value => 0x240, wr => \&common_operations },
		0x280 => { name => "INCF", mask => 0xFC0, value => 0x280, wr => \&common_operations },
		0x2C0 => { name => "DECFSZ", mask => 0xFC0, value => 0x2C0, wr => \&common_operations }
	},
	0x300 => {
		0x300 => { name => "RRF", mask => 0xFC0, value => 0x300, wr => \&common_operations },
		0x340 => { name => "RLF", mask => 0xFC0, value => 0x340, wr => \&common_operations },
		0x380 => { name => "SWAPF", mask => 0xFC0, value => 0x380, wr => \&common_operations },
		0x3C0 => { name => "INCFSZ", mask => 0xFC0, value => 0x3C0, wr => \&common_operations }
	},
	0x400 => { name => "BCF", mask => 0xF00, value => 0x400, wr => \&bits_operations },
	0x500 => { name => "BSF", mask => 0xF00, value => 0x500, wr => \&bits_operations },
	0x600 => { name => "BTFSC", mask => 0xF00, value => 0x600, wr => \&bits_operations },
	0x700 => { name => "BTFSS", mask => 0xF00, value => 0x700, wr => \&bits_operations },

	0x800 => { name => "RETLW", mask => 0xF00, value => 0x800, wr => \&literal_operations },
	0x900 => { name => "CALL", mask => 0xF00, value => 0x900, wr => \&literal_operations },

	0xA00 => { name => "GOTO", mask => 0xE00, value => 0xA00, wr => \&goto_operation },
	0xB00 => { name => "GOTO", mask => 0xE00, value => 0xB00, wr => \&goto_operation }, #extra operation, for keep stucture

	0xC00 => { name => "MOVLW", mask => 0xF00, value => 0xC00, wr => \&literal_operations,
		ex => sub {
			my $self = shift;
			my $cmd = shift;
			my $literal = $cmd&0x0FF;
			$self->{w} = $literal;
			return;
		} },
	0xD00 => { name => "IORLW", mask => 0xF00, value => 0xD00, wr => \&literal_operations },
	0xE00 => { name => "ANDLW", mask => 0xF00, value => 0xE00, wr => \&literal_operations },
	0xF00 => { name => "XORLW", mask => 0xF00, value => 0xF00, wr => \&literal_operations }
};

sub new {
	my $class_name = shift;
	my $params     = shift;
	my $colorise   = $params->{colorise}||1;
	my $count_op_bytes   = $params->{count_op_bytes}||2;

	my $w = 0;

	my $reg = {
		indf => 0,
		tmr0 => 0,
		pcl => 0,
		status => 0,
		fsr => 0,
		porta => 0,
		portb => 0,
		portc => 0,
		cgpr => (), #common gpr
	};

	#TODO add GPC
	#Bank0 10h-1Fh
	#Bank1 30h-3Fh
	#Bank2 50h-5Fh
	#Bank3 70h-7Fh

	return bless {
		colorise       => $colorise,
		count_op_bytes => $count_op_bytes,
		reg => $reg,
		w => $w,
	}, $class_name;
}

sub DESTROY {
	my $self = shift;
}

sub close {
	&DESTROY;
}

sub op_exec {
	my $self = shift;
	my $op = shift;

	my $mc = get_mc($self, $op);
	&{$mc->{ex}}($self, $op) if ( defined($mc->{ex}) );

}

sub get_mc {
	my $self = shift;
	my $op = shift;
	my $level1 = $op & 0xF00;
	if ( $level1 < 0x400 ) {
		#complicate op
		my $level2 = $op & 0xFC0;
		if ( $level2 < 0x100 ) {
			#more complicate op
			my $level3 = $op & 0xFE0;
			if ( $level3 < 0x020 ) {
				if ( defined($MC->{$level1}->{$level2}->{$op}) ) {
					return $MC->{$level1}->{$level2}->{$op};
				}
				else {
					return;
				}
			}
			else {
				if ( defined($MC->{$level1}->{$level3}) ) {
					return $MC->{$level1}->{$level3};
				}
				else {
					return;
				}
			}
		}
		else {
			return $MC->{$level1}->{$level2}; #pointer to MC structure
		}
	}
	else {
		#simple instruction
		return $MC->{$level1}; #pointer to MC structure
	}
}

sub is_spec_addr {
	my $self = shift;
	my $addr = shift;
	my $cmd = shift;

	$addr = $addr / 2;
	if ( defined($ADDRS->{$addr}) ) {
		if ( defined($ADDRS->{$addr}->{wr}) ) {
			return &{$ADDRS->{$addr}->{wr}}($cmd);
		}
		else {
			return $ADDRS->{$addr}->{name};
		}
	}

	return 0;
}

sub mc_decode {
	my $self = shift;

}

sub tris_operation {
	my $cmd = shift;
	my $reg = $cmd&0x007;
	printf("reg %s (%s)", cc(sprintf("0x%02X",$reg), $colors->{'reg'}), cc(get_reg($reg), $colors->{'reg'}));
}

sub goto_operation {
	my $cmd = shift;
	my $address = ($cmd & 0x1FF) * $count_op_bytes;
	printf("address %s", cc(sprintf("0x%04X",$address), $colors->{'addr'}));
}

sub common_operations {
	my $cmd = shift;
	my $direction = $cmd&0x020;
	my $reg = ($cmd&0x01F);
	printf("reg %s (%s) => %s", cc(sprintf("0x%02X",$reg), $colors->{'reg'}), cc(get_reg($reg), $colors->{'reg_name'}), cc(($direction?get_reg($reg):'W'), $colors->{'reg_name'}));
}

sub clear_operations {
	my $cmd = shift;
	my $direction = $cmd&0x020;
	my $reg = ($cmd&0x01F);
	if ( $direction ) {
		#clear register
		printf("reg %s (%s)", cc(sprintf("0x%02X",$reg), $colors->{'reg'}), cc(get_reg($reg), $colors->{'reg_name'}));
	}
	else {
		#clear W
		printf("reg (%s)", cc('W', $colors->{'reg_name'}));
	}

}

sub bits_operations {
	my $cmd = shift;
	my $bits = ($cmd&0x0E0)>>5;
	my $reg = ($cmd&0x01F);
	printf("reg %s (%s) bits %s",cc(sprintf("0x%02X",$reg), $colors->{'reg'}), cc(get_reg($reg), $colors->{'reg_name'}), cc(sprintf("%1d", $bits), $colors->{'bit'}));
}

sub literal_operations {
	my $cmd = shift;
	my $literal = $cmd&0x0FF;
	printf("literal %s", cc(sprintf("0x%02X",$literal), $colors->{'literal'}));
}

sub get_reg {
	my $reg = shift;
	return $REG->{$reg} if ( defined($REG->{$reg}));
	return 'GPR';
}

#colorise str
sub cc {
	#my $self = shift;
	my $str = shift;
	my $color = shift;
	#if ( $self->{colorise} ) {
	if ( 1 ) {
		return colored($str, $color);
	}
	else {
		return $str;
	}
}

1;
