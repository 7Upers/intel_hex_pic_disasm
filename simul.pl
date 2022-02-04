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

sub wait_press {
	<STDIN>;
	return;
}

open (my $fh, "<:encoding(UTF8)", $ARGV[0]) or die 'file '.$ARGV[0].' can not open: '.$!;

my $line = 1;
my $addr_offset = 0;

my %prog_mem;

while (<$fh>)
{
	chomp; #drop last carrige return

	#printf("%s\n", $_);

	my $bin = pack( 'H*', substr( $_, 1 ) );

	if ( /^:(\w{2})(\w{4})(\w{2})(\w*)(\w{2})$/ ) {
		my ($LL, $AAAA, $TT, $DD, $CC) = ($1, $2, $3, $4, $5);

		my $length = hex($LL);
		my $type = hex($TT);
		my $addr = ($addr_offset||hex($AAAA)) / 2; #two bytes per op code

		if ( $type == 0 ) {
			my $bytes_h = get_bytes($DD);
			#swap_bytes($bytes_h);

			my $op;

			#TODO open cycle by $length/2 and collect op word manualy e.g. $bytes_h->[i+1].$bytes_h->[1]

			my $line_data_index = 0;
			my $programm_counter = 0;
			while ( $line_data_index < $length ) {
				#collect op code from 2 bytes, and reverse them
				$op = $bytes_h->[$line_data_index + 1].$bytes_h->[$line_data_index];

				$prog_mem{$addr + $programm_counter} = hex($op);

#				printf("addr=%04d op=%04X\n", ($addr + $programm_counter), hex($op));
#				wait_press();

				$line_data_index += 2;
				$programm_counter += 1;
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


#start simul
my $engine = PIC16F57->new();
$engine->reset_cpu();

my $programm_counter = 0;
while ($programm_counter < 0x1FFF) {
	printf("%s\n", $engine->get_cpu_state());
	printf("%s\n", $engine->get_mem_dump());


	printf("%08d:", $programm_counter);
	if ( defined($prog_mem{$programm_counter}) ) {
		printf("%04X", $prog_mem{$programm_counter});

		my $mc = $engine->get_mc($prog_mem{$programm_counter});
		printf(" %s ", cc(sprintf("%6s", $mc->{name}), 'green'));
		&{$mc->{wr}}($prog_mem{$programm_counter}) if ( defined($mc->{wr} ) );

		wait_press();
		$engine->op_exec($prog_mem{$programm_counter});
	}
#	printf("\n");

	$programm_counter++;
}

exit 0;
