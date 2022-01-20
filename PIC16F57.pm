package PIC16F57;

use strict;
use warnings;

use Term::ANSIColor;

use vars qw(@ISA $VERSION $colorise);

use constant VERSION => '1.0';
our $colorise = 1;
my $count_op_bytes = 2;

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

use constant OPS => [
	{ name => "ADDWF", mask => 0xFCF, value => 0x1C0, wr => \&common_operations },
	{ name => "ANDWF", mask => 0xFCF, value => 0x140, wr => \&common_operations },
	{ name => "CLRF", mask => 0xFE0, value => 0x060,
		wr => sub { my $cmd = shift;
			my $reg = $cmd&0x1F;
			printf(" reg %s (%s)",cc(sprintf("0x%02X",$reg), 'yellow'), get_reg($reg));
		}
	},
	{ name => "CLRW", mask => 0xFFF, value => 0x040 },
	{ name => "COMF", mask => 0xFC0, value => 0x240, wr => \&common_operations },
	{ name => "DECF", mask => 0xFC0, value => 0x0C0, wr => \&common_operations },
	{ name => "DECFSZ", mask => 0xFC0, value => 0x2C0, wr => \&common_operations },
	{ name => "INCF", mask => 0xFC0, value => 0x280, wr => \&common_operations },
	{ name => "INCFSZ", mask => 0xFC0, value => 0x3C0, wr => \&common_operations },
	{ name => "IORWF", mask => 0xFC0, value => 0x100, wr => \&common_operations },
	{ name => "MOVF", mask => 0xFC0, value => 0x200, wr => \&common_operations },
	{ name => "MOVWF", mask => 0xFE0, value => 0x020,
		wr => sub {
			my $cmd = shift;
			my $reg = ($cmd&0x01F);
			printf(" reg %s (%s) ",cc(sprintf("0x%02X",$reg), 'yellow'), get_reg($reg));
		}
	},
	{ name => "NOP", mask => 0xFFF, value => 0x000 },
	{ name => "RLF", mask => 0xFC0, value => 0x340, wr => \&common_operations },
	{ name => "RRF", mask => 0xFC0, value => 0x300, wr => \&common_operations },
	{ name => "SUBWF", mask => 0xFC0, value => 0x080, wr => \&common_operations },
	{ name => "SWAPF", mask => 0xFC0, value => 0x380, wr => \&common_operations },
	{ name => "XORWF", mask => 0xFC0, value => 0x180, wr => \&common_operations },

	#bit-oriented operation
	{ name => "BCF", mask => 0xF00, value => 0x400, wr => \&bits_operations },
	{ name => "BSF", mask => 0xF00, value => 0x500, wr => \&bits_operations },
	{ name => "BTFSC", mask => 0xF00, value => 0x600, wr => \&bits_operations },
	{ name => "BTFSS", mask => 0xF00, value => 0x700, wr => \&bits_operations },

	#literal and control operations
	{ name => "ANDLW", mask => 0xF00, value => 0xE00, wr => \&literal_operations },
	{ name => "CALL", mask => 0xF00, value => 0x900, wr => \&literal_operations },
	{ name => "CLRWDT", mask => 0xFFF, value => 0x004 },
	{ name => "GOTO", mask => 0xE00, value => 0xA00,
		wr => sub { my $cmd = shift;
			my $address = ($cmd&0x1FF)*$count_op_bytes;
			printf(" address %s",cc(sprintf("0x%04X",$address), 'green'));
		}
	},
	{ name => "IORLW", mask => 0xF00, value => 0xD00, wr => \&literal_operations },
	{ name => "MOVLW", mask => 0xF00, value => 0xC00, wr => \&literal_operations },
	{ name => "OPTION", mask => 0xFFF, value => 0x002 },
	{ name => "RETLW", mask => 0xF00, value => 0x800, wr => \&literal_operations },
	{ name => "SLEEP", mask => 0xFFF, value => 0x003 },
	{ name => "TRIS", mask => 0x008, value => 0x000,
		wr => sub { my $cmd = shift;
			my $reg = $cmd&0x007;
			printf(" reg %s (%s)",cc(sprintf("0x%02X",$reg), 'yellow'), get_reg($reg));
		}
	},
	{ name => "XORLW", mask => 0xF00, value => 0xF00, wr => \&literal_operations }
];

sub common_operations {
	my $cmd = shift;
	my $direction = $cmd&0x020;
	my $reg = ($cmd&0x01F);
	printf(" reg %s (%s) result into %s",cc(sprintf("0x%02X",$reg), 'yellow'), get_reg($reg), cc(($direction?get_reg($reg):'W'), 'bright_blue'));
}

sub bits_operations {
	my $cmd = shift;
	my $bits = ($cmd&0x0E0)>>5;
	my $reg = ($cmd&0x01F);
	printf(" reg %s (%s) bits %s",cc(sprintf("0x%02X",$reg), 'yellow'), get_reg($reg), cc(sprintf("%1d", $bits), 'blue'));
}

sub literal_operations {
	my $cmd = shift;
	my $literal = $cmd&0x0FF;
	printf(" literal %s", cc(sprintf("0x%02X",$literal), 'magenta'));
}

sub get_reg {
	my $reg = shift;
	return $REG->{$reg} if ( defined($REG->{$reg}));
	return 'GPR';
}

#colorise str
sub cc {
	my $count_op_bytestr = shift;
	my $color = shift;
	if ( $colorise ) {
		return colored($count_op_bytestr, $color);
	}
	else {
		return $count_op_bytestr;
	}
}

1;
