#!/usr/bin/perl

use strict;
use warnings;

my $debug = 1;

use Term::ANSIColor;

if ( ! defined($ARGV[0]) ) {
	print "usage: $0 <intel dump.hex> [data spliter by byte]\n";
	exit 1;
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
	my $s = $ARGV[1]; #split count
	my $result = '';

	if (( defined($s) )&&( $s =~ /^\d+$/ )&&( $s != 0 )) {
		my @data_bytes = unpack("(A2)*", $data);

		swap_bytes(\@data_bytes);

		my $dc = 0; #data counter
		foreach (@data_bytes) {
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
	}
	else {
		printf("line %d has error\n", $line);
		exit 2;
	}
	$line++;
}
close($fh);

exit 0;
