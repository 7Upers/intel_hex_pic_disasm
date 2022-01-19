#!/usr/bin/perl

use strict;
use warnings;

my $debug = 1;

use Term::ANSIColor;

if ( ! defined($ARGV[0]) ) {
	print "usage: $0 <intel dump.hex>\n";
	exit 1;
}

sub get_summ {
	my $str = shift;
	my $summ = 0;

	my @arr = split

	return $summ;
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
			colored($DD, 'bright_white on_blue'),
			#colored($CC, 'bright_white on_red'),
		);

		#checking
		
		if ( hex($LL) != (length($DD)/2) ) {
			printf(colored('- length incorrect', 'bright_white on_red'));
		}

		if ( unpack( "%8C*", $bin ) != 0 ) {
			printf("==>".unpack( "%8C*", $bin )."===<");
			printf(colored(" $CC- check summ error", 'bright_white on_red'));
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
