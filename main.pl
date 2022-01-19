#!/usr/bin/perl

use strict;
use warnings;

my $debug = 1;
my $colorise = 1;

use Term::ANSIColor;

use Data::Dumper;



#colorise str
sub cc {
	my $str = shift;
	my $color = shift;
	if ( $colorise ) {
		return colored($str, $color);
	}
	else {
		return $str;
	}
}

my $OPS = [
	{ name => "ADDWF", mask => 0xFCF, value => 0x1C0 },
	{ name => "ANDWF", mask => 0xFCF, value => 0x140 },
	{ name => "CLRF", mask => 0xFE0, value => 0x060,
		wr => sub { my $cmd = shift;
			my $reg = $cmd&0x1F;
			printf(" reg %s",cc(sprintf("0x%02X",$reg), 'yellow'));
		}
	},
	{ name => "CLRW", mask => 0xFFF, value => 0x040 },
	{ name => "COMF", mask => 0xFC0, value => 0x240 },
	{ name => "DECF", mask => 0xFC0, value => 0x0C0 },
	{ name => "DECFSZ", mask => 0xFC0, value => 0x2C0 },
	{ name => "INCF", mask => 0xFC0, value => 0x280 },
	{ name => "INCFSZ", mask => 0xFC0, value => 0x3C0 },
	{ name => "IORWF", mask => 0xFC0, value => 0x100 },

	{ name => "NOP", mask => 0xFFF, value => 0x000 },

	{ name => "BCF", mask => 0xF00, value => 0x400,
		wr => sub { my $cmd = shift;
			my $bits = ($cmd&0x0E0)>>5;
			my $reg = ($cmd&0x01F);
			printf(" reg %s bits %s",cc(sprintf("0x%02X",$reg), 'yellow'), cc(sprintf("%03b", $bits), 'blue'));
		}
	},

	{ name => "GOTO", mask => 0xE00, value => 0xA00,
		wr => sub { my $cmd = shift;
			my $addr = $cmd&(~0xE00);
			printf(" addr %s",cc(sprintf("0x%03X",$addr), 'green'));
		}
	},

];

if ( ! defined($ARGV[0]) ) {
	print "usage: $0 <intel dump.hex> [data spliter by byte]\n";
	exit 1;
}

my $s = 0; #split count
if (( defined($ARGV[1]) )&&( $ARGV[1] =~ /^\d+$/ )) {
	$s = $ARGV[1];
}

sub get_bytes {
	my $data = shift;
	my @data_bytes = unpack("(A2)*", $data);
	return \@data_bytes;
}

sub swap_bytes {
	my $data = shift;

	my $i = 0;
	my $tmp = '';
	while ($i < $#{$data}) {
		$tmp = $$data[$i];
		$$data[$i] = $$data[$i+1];
		$$data[$i+1] = $tmp;
		$i += 2;
	}

	return 1;
}

sub get_data_split {
	my $data = shift;
	my $result = '';

	if ( $s ) {
		my $bytes_h = get_bytes($data);

		swap_bytes($bytes_h);

		my $dc = 0; #data counter
		foreach (@{$bytes_h}) {
			if (( $result )&&( $dc%$s == 0 )) {
				#has yet data - split it
				$result .= ' ';
			}
			$result .= colored($_, 'bright_white on_blue');
			$dc++;
		}
		return $result;
	}
	else {
		return colored($data, 'bright_white on_blue');
	}
}

open (my $fh, "<:encoding(UTF8)", $ARGV[0]) or die 'file '.$ARGV[0].' can not open: '.$!;
my $line = 1;
while (<$fh>)
{
	if ( /^:00000001FF/ ) {
		#printf("%s\n", colored($_, 'red'));
		last;
	}

	chomp; #drop last carrige return

	my $bin = pack( 'H*', substr( $_, 1 ) );

	if ( /^:(\w{2})(\w{4})(\w{2})(\w+)(\w{2})$/ ) {
		my ($LL, $AAAA, $TT, $DD, $CC) = ($1, $2, $3, $4, $5);
		printf("%s %s %s",
			#colored($LL, 'bright_white on_blue'),
			colored($AAAA, 'red'),
			colored($TT, 'bright_white on_green'),
			get_data_split($DD),
			#colored($CC, 'bright_white on_red'),
		);

		#checking

		if ( hex($LL) != (length($DD)/2) ) {
			printf(colored(" $LL - length incorrect", 'bright_white on_red'));
		}

		if ( unpack( "%8C*", $bin ) != 0 ) {
			printf(colored(" $CC - check summ error", 'bright_white on_red'));
		}

		printf("\n");

		#dump
		my $addr = hex($AAAA);
		my $bytes_h = get_bytes($DD);
		swap_bytes($bytes_h);
		my $dc = 1; #data counter
		my $op;
		foreach (@{$bytes_h}) {
			if (( defined($op) )&&( $dc%$s == 0 )) {
				$op .= $_;
				printf("%04X\t%s", ($addr + $dc/2 - 1), colored($op, 'bright_white on_blue'));
				my $cmd = hex($op);

				#detect op code
				foreach (@{$OPS}) {
					if ( ($cmd&$_->{mask}) == $_->{value} ) {
						printf(" - %s", $_->{name});

						&{$_->{wr}}($cmd) if ( defined($_->{wr} ) );

						last;
					}
				}

				printf("\n");
				$op = '';
			}
			else {
				$op .= $_;
			}
			$dc++;
		}
	}
	else {
		printf("line %d has error\n", $line);
		exit 2;
	}
	$line++;
}
close($fh);

exit 0;
