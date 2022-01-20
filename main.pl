#!/usr/bin/perl

use strict;
use warnings;

my $debug = 1;
my $colorise = 1;

use lib ".";
use pic16f57;

use Term::ANSIColor;

use Data::Dumper;

my $count_op_bytes = 2;

if ( ! defined($ARGV[0]) ) {
	print "usage: $0 <intel dump.hex> [data spliter by byte]\n";
	exit 1;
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
			if (( defined($op) )&&( $dc%$count_op_bytes == 0 )) {
				$op .= $_;
				printf("%04X\t%s", ($addr + $dc/2 - 1), colored($op, 'bright_white on_blue'));
				my $cmd = hex($op);

				#detect op code
				foreach (@{scalar(pic16f57::OPS)}) {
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
