package PIC16F57;

use strict;
use warnings;
use Readonly;

use Term::ANSIColor;

use vars qw(@ISA $VERSION $colorise);

use constant VERSION => '1.0';

our $count_op_bytes = 2;
my $color_enabled = 1;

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

Readonly my $INDF => 0x00; #TODO read reg by addr from FSR
Readonly my $TMR0 => 0x01;
Readonly my $PCL => 0x02;
Readonly my $STATUS => 0x03; #7-PA2 6-PA1 5-PA0 4-#TO 3-#PD 2-Z 1-DC 0-C
Readonly my $FSR => 0x04;
Readonly my $PORTA => 0x05;
Readonly my $PORTB => 0x06;
Readonly my $PORTC => 0x07;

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
			0x000 => { name => "NOP", ex => sub {
					my $self = shift;
					return;
				}
			},
			0x002 => { name => "OPTION", ex => sub {
					my $self = shift;
					$self->{option} = $self->{w};
					return;
				}
			},
			0x003 => { name => "SLEEP",
				ex => sub {
					my $self = shift;
					$self->{mem}->{$STATUS} |= (1<<5); #set #TO
					$self->{mem}->{$STATUS} &= ~(1<<4); #reset #PD
					#TODO reset WDT counter
					#TODO reset WDT prescaller
					return;
				}
		 	},
			0x004 => { name => "CLRWDT",
				ex => sub {
					my $self = shift;
					$self->{mem}->{$STATUS} |= ((1<<4)|(1<<5)); #set #PD #TO
					#TODO reset WDT counter
					#TODO reset WDT prescaller
					return;
				}
		 	},
			0x005 => { name => "TRISA", wr => \&tris_operation, #kind of TRIS
				ex => sub {
					my $self = shift;
					$self->{tris}->{a} = $self->{w};
					return;
				}
		 	},
			0x006 => { name => "TRISB", wr => \&tris_operation, #kind of TRIS
				ex => sub {
					my $self = shift;
					$self->{tris}->{b} = $self->{w};
					return;
				}
		 	},
			0x007 => { name => "TRISC", wr => \&tris_operation,  #kind of TRIS
				ex => sub {
					my $self = shift;
					$self->{tris}->{c} = $self->{w};
					return;
				}
		 	},
		},

		#third level mask 0xFE0
		0x020 => { name => "MOVWF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $reg = ($cmd&0x01F);
				$self->{mem}->{$reg} = $self->{w};
				return;
			}
	 	},
		0x040 => { name => "CLRW", wr => \&clear_operations,
			ex => sub {
				my $self = shift;
				$self->{w} = 0;
				check_zero($self, 0); #set zero flag
				return;
			}
		},
		0x060 => { name => "CLRF", wr => \&clear_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $reg = ($cmd&0x01F);
				$self->{mem}->{$reg} = 0;
				check_zero($self, 0); #set zero flag
				return;
			}
		},
		0x080 => { name => "SUBWF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $result = $self->{mem}->{$reg} - $self->{w};
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result&0xFF;
				}
				else {
					#result to w
					$self->{w} = $result&0xFF;
				}
				check_zero($self, $result);
				check_carry($self, $result);
				check_digit_carry($self, $result);
				return;
			}
		},
		0x0C0 => { name => "DECF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $result = $self->{mem}->{$reg} - 1;
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result;
				}
				else {
					#result to w
					$self->{w} = $result;
				}
				check_zero($self, $result);
				return;
			}
		}
	},
	#second level mask 0xFC0
	0x100 => {
		0x100 => { name => "IORWF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $result = $self->{mem}->{$reg} | $self->{w};
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result;
				}
				else {
					#result to w
					$self->{w} = $result;
				}
				check_zero($self, $result);
				return;
			}
	 	},
		0x140 => { name => "ANDWF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $result = $self->{mem}->{$reg} & $self->{w};
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result;
				}
				else {
					#result to w
					$self->{w} = $result;
				}
				check_zero($self, $result);
				return;
			}
	 	},
		0x180 => { name => "XORWF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $result = $self->{mem}->{$reg} ^ $self->{w};
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result;
				}
				else {
					#result to w
					$self->{w} = $result;
				}
				check_zero($self, $result);
				return;
			}
	 	},
		0x1C0 => { name => "ADDWF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $result = $self->{mem}->{$reg} + $self->{w};
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result;
				}
				else {
					#result to w
					$self->{w} = $result;
				}
				check_zero($self, $result);
				check_carry($self, $result);
				check_digit_carry($self, $result);
				return;
			}
	 	}
	},
	0x200 => {
		0x200 => { name => "MOVF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $result = $self->{mem}->{$reg};
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result;
				}
				else {
					#result to w
					$self->{w} = $result;
				}
				check_zero($self, $result);
				return;
			}
	 	},
		0x240 => { name => "COMF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $result = ~$self->{mem}->{$reg};
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result;
				}
				else {
					#result to w
					$self->{w} = $result;
				}
				check_zero($self, $result);
				return;
			}
	 	},
		0x280 => { name => "INCF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $result = $self->{mem}->{$reg} + 1;
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result&0xFF;
				}
				else {
					#result to w
					$self->{w} = $result&0xFF;
				}
				check_zero($self, $result);
				return;
			}
	 	},
		0x2C0 => { name => "DECFSZ", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);

				my $result = 1;

				my $result = $self->{mem}->{$reg} - 1;
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result&0xFF;
				}
				else {
					#result to w
					$self->{w} = $result&0xFF;
				}

				check_zero($self, $result);
				return ($self->{pc} + 2) if ($result == 0); #skip next instruction if zero
				return;
			}
	 	}
	},
	0x300 => {
		0x300 => { name => "RRF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $result = $self->{mem}->{$reg} >> 1;
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result&0xFF;
				}
				else {
					#result to w
					$self->{w} = $result&0xFF;
				}

				check_carry($result);
				return;
			}
	 	},
		0x340 => { name => "RLF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $result = $self->{mem}->{$reg} << 1;
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result&0xFF;
				}
				else {
					#result to w
					$self->{w} = $result&0xFF;
				}

				check_carry($result);
				return;
			}
	 	},
		0x380 => { name => "SWAPF", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $nibble1 = ($self->{mem}->{$reg} & 0xF0) >> 4;
				my $nibble2 = ($self->{mem}->{$reg} & 0x0F) << 4;
				my $result = $nibble1 | $nibble2;
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result&0xFF;
				}
				else {
					#result to w
					$self->{w} = $result&0xFF;
				}

				return;
			}
	 	},
		0x3C0 => { name => "INCFSZ", wr => \&common_operations,
			ex => sub {
				my $self = shift;
				my $cmd = shift;
				my $dst = ($cmd&0x020);
				my $reg = ($cmd&0x01F);
				my $result = $self->{mem}->{$reg} + 1;
				if ( $dst ) {
					#result ro file
					$self->{mem}->{$reg} = $result&0xFF;
				}
				else {
					#result to w
					$self->{w} = $result&0xFF;
				}

				check_zero($self, $result);
				return ($self->{pc} + 2) if ($result == 0); #skip next instruction if zero
				return;
			}
	 	}
	},
	0x400 => { name => "BCF", wr => \&bits_operations,
		ex => sub {
			my $self = shift;
			my $cmd = shift;
			my $bit = ($cmd&0xE0)>>5;
			my $reg = ($cmd&0x1F);
			$self->{mem}->{$reg} = $self->{mem}->{$reg} & (~(1<<$bit));
			return;
		}
	},
	0x500 => { name => "BSF", wr => \&bits_operations,
		ex => sub {
			my $self = shift;
			my $cmd = shift;
			my $bit = ($cmd&0xE0)>>5;
			my $reg = ($cmd&0x1F);
			$self->{mem}->{$reg} = $self->{mem}->{$reg} | (1<<$bit);
			return;
		}
	},
	0x600 => { name => "BTFSC", wr => \&bits_operations,
		ex => sub {
			my $self = shift;
			my $cmd = shift;

			my $bit = ($cmd&0xE0)>>5;
			my $reg = ($cmd&0x1F);

			if ( !($self->{mem}->{$reg} & (1<<$bit)) ) {
				return ($self->{pc} + 2); #skip next OP
			}
			return;
		}
	},
	0x700 => { name => "BTFSS", wr => \&bits_operations,
		ex => sub {
			my $self = shift;
			my $cmd = shift;

			my $bit = ($cmd&0xE0)>>5;
			my $reg = ($cmd&0x1F);

			if ($self->{mem}->{$reg} & (1<<$bit)) {
				return ($self->{pc} + 2); #skip next OP
			}
			return;
		}
	},

	0x800 => { name => "RETLW", wr => \&literal_operations,
		ex => sub {
			my $self = shift;
			my $cmd = shift;

			my $literal = $cmd&0x0FF;
			$self->{w} = $literal;

			my $addr = $self->{pc} = pop(@{$self->{stack}});
			return $addr;
		}
	},
	0x900 => { name => "CALL", wr => \&literal_operations,
		ex => sub {
			my $self = shift;
			my $cmd = shift;

			push(@{$self->{stack}}, ($self->{pc} + 1));

			my $addr = (($self->{mem}->{$STATUS} & 0x60) << 4) | ($cmd & 0x0FF);
			return $addr;
		}
	},

	0xA00 => { name => "GOTO", wr => \&goto_operation,
		ex => sub {
			my $self = shift;
			my $cmd = shift;
			my $addr = (($self->{mem}->{$STATUS} & 0x60) << 4) | ($cmd & 0x1FF);
			return $addr;
		}
	},
	0xB00 => { name => "GOTO", wr => \&goto_operation, #extra operation, for keep stucture
		ex => sub {
			my $self = shift;
			my $cmd = shift;
			my $addr = (($self->{mem}->{$STATUS} & 0x60) << 4) | ($cmd & 0x1FF);
			return $addr;
		}
	},

	0xC00 => { name => "MOVLW", mask => 0xF00, value => 0xC00, wr => \&literal_operations,
		ex => sub {
			my $self = shift;
			my $cmd = shift;
			my $literal = $cmd&0x0FF;
			$self->{w} = $literal;
			return;
		}
	},
	0xD00 => { name => "IORLW", wr => \&literal_operations,
		ex => sub {
			my $self = shift;
			my $cmd = shift;
			my $literal = $cmd&0x0FF;
			$self->{w} = $self->{w} | $literal;
			check_zero($self, $self->{w});
			return;
		}
	},
	0xE00 => { name => "ANDLW", wr => \&literal_operations,
		ex => sub {
			my $self = shift;
			my $cmd = shift;
			my $literal = $cmd&0x0FF;
			$self->{w} = $self->{w} & $literal;
			check_zero($self, $self->{w});
			return;
		}
	},
	0xF00 => { name => "XORLW", wr => \&literal_operations,
		ex => sub {
			my $self = shift;
			my $cmd = shift;
			my $literal = $cmd&0x0FF;
			$self->{w} = $self->{w} ^ $literal;
			check_zero($self, $self->{w});
			return;
		}
	}
};

sub new {
	my $class_name = shift;
	my $params     = shift;
	my $mem_size = 0x80;
	my $colorise   = $params->{colorise};
	my $count_op_bytes   = $params->{count_op_bytes}||2;

	if ((defined($colorise))&&( $colorise )) {
		$color_enabled = 1;
	}
	else {
		$color_enabled = 0;
	}

	my $pc = 0; #programm counter
	my $w = 0;
	my $option = 0; # 7- 6- 5-T0CS 4-T0SE 3-PSA 2-PS2 1-PS1 0-PS0
	my $tris = {};
	my $mem = {};
	my @stack = ();

	return bless {
		colorise       => $colorise,
		count_op_bytes => $count_op_bytes,

		mem_size => $mem_size,
		mem => $mem,

		stack => \@stack,

		pc => $pc,
		w => $w,
		option => $option,
		tris => $tris,
	}, $class_name;
}

sub reset_cpu {
	my $self = shift;

	$self->{pc} = 0;
	$self->{w} = 0;
	$self->{option} = 0x3F;
	$self->{tris} = {
		'a' => 0xFF,
		'b' => 0xFF,
		'c' => 0xFF
	};

	$self->{mem} = {
		0 => 0, #indf
		1 => 0, #tmr0
		2 => 0xFF, #pcl
		3 => 0x18, #status
		4 => 0x80, #fsr
		5 => 0, #porta
		6 => 0, #portb
		7 => 0, #portc
	};

	my $i = 8;
	while ( $i < $self->{mem_size} ) {
		$self->{mem}->{$i} = 0x00;
		$i++;
	}
}

sub DESTROY {
	my $self = shift;
}

sub close {
	&DESTROY;
}

sub check_zero {
	my $self = shift;
	my $data = shift;
	if ( $data ) {
		$self->{mem}->{$STATUS} |= (1<<2); #ZERO FLAG PLACE in STATUS reg
	}
	else {
		$self->{mem}->{$STATUS} &= ~(1<<2);
	}
	return;
}

=pod

DC: Digit Carry/Borrow bit (for ADDWF and SUBWF instructions)
	ADDWF
		1 = A carry to the 4th low order bit of the result occurred
		0 = A carry from the 4th low order bit of the result did not occur
	SUBWF
		1 = A borrow to the 4th low order bit of the result did not occur
		0 = A borrow from the 4th low order bit of the result occurred

C: Carry/Borrow bit (for ADDWF, SUBWF and RRF, RLF instructions)
	ADDWF                      SUBWF                          RRF or RLF
	1 = A carry occurred       1 = A borrow did not occur     Loaded with LSb or MSb, respectively
	0 = A carry did not occur  0 = A borrow occurred

=cut

#TODO fix it
sub check_carry {
	my $self = shift;
	my $data = shift;
	if ( $data > 0xFF ) {
		$self->{mem}->{$STATUS} |= (1<<0); #CARRY FLAG PLACE in STATUS reg
	}
	else {
		$self->{mem}->{$STATUS} &= ~(1<<0);
	}
	return;
}

#TODO fix it
sub check_digit_carry {
	my $self = shift;
	my $data = shift;
	if ( $data ) {
		$self->{mem}->{$STATUS} |= (1<<1); #DIGIT CARRY FLAG PLACE in STATUS reg
	}
	else {
		$self->{mem}->{$STATUS} &= ~(1<<1);
	}
	return;
}

sub get_cpu_state {
	my $self = shift;
	return sprintf("pc=%04Xh w=%02Xh option=%02Xh trisa=%02Xh trisb=%02Xh trisc=%02Xh", $self->{pc}, $self->{w}, $self->{option}, $self->{tris}->{a}, $self->{tris}->{b}, $self->{tris}->{c});
}

sub get_mem_file {
	my $self = shift;
	my $addr = shift;
	my $file_addr = $addr%0x20; #get reg addr in current bank
	if ( ($file_addr & 0xF0) == 0 ) {
		#common in banks
		return $self->{mem}->{$file_addr};
	}
	else {
		return $self->{mem}->{$addr};
	}
}

sub get_mem_dump {
	my $self = shift;
	my $data = '';
	my $i = 0;
	while ( $i < ($self->{mem_size} / 4) ) {
		if ( $i < 0x10 ) {
			my $line = sprintf("%6s %02Xh: %02Xh %08b\n",($REG->{$i}||'') , $i, get_mem_file($self, $i), get_mem_file($self, $i));
			$data .= cc($line, 'bright_blue');
		}
		else {
			my $line = sprintf("%6s %02Xh: %02Xh %02Xh %02Xh %02Xh \n",($REG->{$i}||'') , $i, get_mem_file($self, $i), get_mem_file($self, $i + 0x20), get_mem_file($self, $i + 0x40), get_mem_file($self, $i + 0x60));
			$data .= $line;
		}
		if ( $i == 0x0F ) {
			$data .= "\n            00  20  40  60\n";
		}

		$i++;
	}

	#show current memory bank
	$data .= "            ";
	$i = 0;
	while ( $i < (($self->{mem}->{$FSR} & 0x60) >> 5)) {
		$data .= '    ';
		$i++
	}
	$data .= '^^^';

	return $data;
}

sub op_exec {
	my $self = shift;
	my $op = shift;

	my $mc = get_mc($self, $op);

	if ( defined($mc->{ex}) ) {
		my $addr = &{$mc->{ex}}($self, $op);
		if ( defined($addr) ) {
			$self->{pc} = $addr;
		}
		else {
			$self->{pc}++; #increment programm counter
		}
	}
	else {
		$self->{pc}++; #increment programm counter
	}

	return;
}

sub get_pc {
	my $self = shift;
	return $self->{pc};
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
	return sprintf("reg %s (%s)", cc(sprintf("0x%02X",$reg), $colors->{'reg'}), cc(get_reg($reg), $colors->{'reg'}));
}

sub goto_operation {
	my $cmd = shift;
	my $address = ($cmd & 0x1FF); #TODO add offset
	return sprintf("address %s", cc(sprintf("0x%04X",$address), $colors->{'addr'}));
}

sub common_operations {
	my $cmd = shift;
	my $direction = $cmd&0x020;
	my $reg = ($cmd&0x01F);
	return sprintf("reg %s (%s) => %s", cc(sprintf("0x%02X",$reg), $colors->{'reg'}), cc(get_reg($reg), $colors->{'reg_name'}), cc(($direction?get_reg($reg):'W'), $colors->{'reg_name'}));
}

sub clear_operations {
	my $cmd = shift;
	my $direction = $cmd&0x020;
	my $reg = ($cmd&0x01F);
	if ( $direction ) {
		#clear register
		return sprintf("reg %s (%s)", cc(sprintf("0x%02X",$reg), $colors->{'reg'}), cc(get_reg($reg), $colors->{'reg_name'}));
	}
	else {
		#clear W
		return sprintf("reg (%s)", cc('W', $colors->{'reg_name'}));
	}

}

sub bits_operations {
	my $cmd = shift;
	my $bits = ($cmd&0x0E0)>>5;
	my $reg = ($cmd&0x01F);
	return sprintf("reg %s (%s) bits %s",cc(sprintf("0x%02X",$reg), $colors->{'reg'}), cc(get_reg($reg), $colors->{'reg_name'}), cc(sprintf("%1d", $bits), $colors->{'bit'}));
}

sub literal_operations {
	my $cmd = shift;
	my $literal = $cmd&0x0FF;
	return sprintf("literal %s", cc(sprintf("0x%02X",$literal), $colors->{'literal'}));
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
	if ( $color_enabled ) {
		return colored($str, $color);
	}
	else {
		return $str;
	}
}

1;
