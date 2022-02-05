#!/usr/bin/perl

use strict;
use warnings;

use Getopt::Std;
use Term::ANSIColor;

use lib ".";
use PIC16F57;


use Data::Dumper;

my $colorise = 1;
my $count_op_bytes = 2;

my %opts;
getopts('cdnhfp', \%opts);

if (( defined($opts{h}) )||(! defined($ARGV[0])))
{
	print <<HELP;
	usage: $0  [options] <intel dump.hex>
		-h		Print this usage information.
		-c		Disable colorise.
		-d		Enable disasm.
		-n		Do not show NOPs
		-f		Do not show 0xFFF
		-p		show PC (programm counter) instead absolute address
HELP
	exit 0;
}

if ( defined($opts{c}) ) {
	$colorise = 0;
	$PIC16F57::colorise = 0;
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

	if ( $count_op_bytes ) {
		my $bytes_h = get_bytes($data);

		swap_bytes($bytes_h);

		my $dc = 0; #data counter
		foreach (@{$bytes_h}) {
			if (( $result )&&( $dc%$count_op_bytes == 0 )) {
				#has yet data - split it
				$result .= ' ';
			}
			$result .= cc($_, 'bright_white on_blue');
			$dc++;
		}
		return $result;
	}
	else {
		return cc($data, 'bright_white on_blue');
	}
}

open (my $fh, "<:encoding(UTF8)", $ARGV[0]) or die 'file '.$ARGV[0].' can not open: '.$!;

my $engine = PIC16F57->new();

my $line = 1;
my $addr_offset = 0;
my $next_addr = 0;
my $skip_op = 0; #flag is true if op code skipped
while (<$fh>)
{
	chomp; #drop last carrige return

	my $bin = pack( 'H*', substr( $_, 1 ) );

	if ( /^:(\w{2})(\w{4})(\w{2})(\w*)(\w{2})$/ ) {
		my ($LL, $AAAA, $TT, $DD, $CC) = ($1, $2, $3, $4, $5);

		my $length = hex($LL);
		my $type = hex($TT);
		my $addr = $addr_offset||(hex($AAAA)&0xFFFF);

		if ( $addr > $next_addr ) {
			#separator
			printf("...\n");
		}
		$next_addr = $addr + $length;

		if ( $type == 0 ) {
			unless ( defined($opts{d}) )
			{
				printf("%s %s\n",
					#cc($LL, 'bright_white on_blue'),
					cc(sprintf("%08X", $addr), 'red'),
					#cc($TT, 'bright_white on_green'),
					get_data_split($DD),
					#cc($CC, 'bright_white on_red'),
				);

				#checking
				if ( hex($LL) != (length($DD)/2) ) {
					printf(cc("\t$LL - length incorrect\n", 'bright_white on_red'));
				}

				if ( unpack( "%8C*", $bin ) != 0 ) {
					printf(cc("\t$CC - check summ error\n", 'bright_white on_red'));
				}
			}


			if ( defined($opts{d}) )
			{
				#dump
				my $bytes_h = get_bytes($DD);
				#swap_bytes($bytes_h);

				my $op;
				#TODO open cycle by $length/2 and collect op word manualy e.g. $bytes_h->[i+1].$bytes_h->[1]
				my $data_index = 0;
				my $programm_counter = 0;
				while ( $data_index < $length ) {

					$programm_counter = $data_index / 2;

					#collect op code from 2 bytes, and reverse them
					$op = $bytes_h->[$data_index + 1].$bytes_h->[$data_index];

					if (( defined($opts{n}) )&&( hex($op) == 0x00 )) {
						#do not show NOP
						$skip_op = 1;
					}
					elsif (( defined($opts{f}) )&&( hex($op) == 0xFFF )) {
						#do now show 0xFFF - not programmed
						#be carefully - it can be XORLW literal 0xFF
						$skip_op = 1;
					}
					else {
						if ( $skip_op ) {
							printf("|||\n");
						}
						$skip_op = 0;
						if ( defined($opts{p}) ) {
							printf("%08X\t%s", ($addr/2 + $programm_counter), cc($op, 'bright_white on_blue'));
						}
						else {
							printf("%08X\t%s", ($addr + $data_index), cc($op, 'bright_white on_blue'));
						}

						my $cmd = hex($op);

						if ( my $addr_data = $engine->is_spec_addr($addr, $cmd) ) {
							printf("\t%s", $addr_data);
						}
						else {
							#detect op code
							my $mc = $engine->get_mc($cmd);
							if ( defined($mc) ) {
								printf(" %s ", cc(sprintf("%6s", $mc->{name}), 'green'));
								printf("%s", &{$mc->{wr}}($cmd)) if ( defined($mc->{wr} ) );

								$engine->op_exec($cmd);
							}
							else {
								#wrong op code
								printf(" %s ", cc('WRONG OP CODE', 'red'));
							}
						}

						printf("\n");
					}

					$data_index += 2;
				}
			}
		}
		elsif ( $type == 0x01 ) {
			#end of file
			last;
		}
		elsif ( $type == 0x02 ) {
			#address segment

		}
		elsif ( $type == 0x03 ) {
		}
		elsif ( $type == 0x04 ) {
			#record extendet address
			$addr_offset = hex($DD)<<16;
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
