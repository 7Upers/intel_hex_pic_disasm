#!/usr/bin/perl

use strict;
use warnings;

use Getopt::Std;
use Term::ANSIColor;

use Curses::UI;

use lib ".";
use PIC16F57;


use Data::Dumper;

my $colorise = 0;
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
my $engine = PIC16F57->new({colorise => $colorise});
$engine->reset_cpu();
my $programm_counter = 0;


#prepare window
my $cui = new Curses::UI( -color_support => 1, -mouse_support => 1 );

my @menu = (
	{ -label => 'File',
		-submenu => [
			{ -label => 'Exit      ^Q', -value => \&exit_dialog  }
		]
	},
	{ -label => 'Auto',
		-submenu => [
			{ -label => 'RUN', -value => \&auto_start },
			{ -label => 'STOP', -value => \&auto_stop },
			{ -label => 'RESET', -value => \&cpu_reset },
		]
	},
);

sub exit_dialog()
{
	my $return = $cui->dialog(
		-message   => "Do you really want to quit?",
		-title     => "Are you sure???",
		-buttons   => ['yes', 'no'],
		-selected  => 1,
		-bfg        => "blue",
	);

	exit(0) if $return;
	return;
}

sub auto_start {
	return;
}

sub auto_stop {
	return;
}

my $menu = $cui->add(
	'menu','Menubar',
	-menu => \@menu,
	-fg  => "blue",
);

my $programm = $cui->add(
	'programm', 'Window',
	-border => 1,
	-y    => 1,
	-width => 80,
	-bfg  => 'red',
	-title => "Programm memory",
	-tfg => 'black',
);

my $status = $cui->add(
	'status', 'Window',
	-border => 1,
	-x => 80,
	-y => 1,
	-height => 3,
	-bfg  => 'green',
	-title => "CPU status",
	-tfg => 'black',
);

my $win_ports = $cui->add(
	'porta', 'Window',
	-border => 1,
	-x => 80,
	-y => 4,
	-height => 5,
	-bfg  => 'green',
	-title => "PORTS",
	-tfg => 'black',
);

my $memory = $cui->add(
	'memory', 'Window',
	-border => 1,
	-y => 9,
	-x => 80,
	-bfg  => 'blue',
	-title => "Memory map",
	-tfg => 'black',
);

my $view_programm = $programm->add("view_programm", "TextViewer",
	-text => get_ops_part($programm_counter));

my $view_cpu = $status->add("view_cpu", "TextViewer",
	-text => $engine->get_cpu_state());

make_set_view_port('A', {heigh_line => 3});
make_set_view_port('B', {v_pos => 1});
make_set_view_port('C', {v_pos => 2});

my $view_memory = $memory->add("view_memory", "TextViewer",
	-text => $engine->get_mem_dump());

$cui->set_binding(sub {
	$menu->focus()
}, "\cF");

$cui->set_binding( \&exit_dialog , "\cQ");

#run by op - space
$cui->set_binding(sub {
	$engine->op_exec($prog_mem{$programm_counter});

	$programm_counter = $engine->get_pc();

	$view_programm->text(get_ops_part($programm_counter));
	$view_programm->draw();

	#update status view
	$view_cpu->text($engine->get_cpu_state());
	$view_cpu->draw();

	#update memory view
	$view_memory->text($engine->get_mem_dump());
	$view_memory->draw();
}, " ");

$view_programm->focus();
$cui->mainloop();

sub get_ops_part {
	my $pc = shift; #programm counter
	my $lines = 30;
	my $i = 0;
	my $data = '';
	my $offset = 0;
	while ($i < $lines) {
		$offset = $pc + $i - ($lines/2);
		if (( $offset >= 0 )&&( defined($prog_mem{$offset}) )) {
			if ($offset == $pc) {
				$data .= ">>";
			}
			else {
				$data .= "  ";
			}
			$data .= get_op_disasm($offset)."\n";
		}
		$i++;
	}
	return $data;
}


sub get_op_disasm {
	my $pc = shift; #programm counter
	my $text = '';
	$text .= sprintf("%04Xh: ", $pc);
	if ( defined($prog_mem{$programm_counter}) ) {
		$text .= sprintf("%04X", $prog_mem{$pc});

		my $mc = $engine->get_mc($prog_mem{$pc});
		$text .= cc(sprintf(" %6s ", $mc->{name}), 'green');

		$text .= &{$mc->{wr}}($prog_mem{$pc}) if ( defined($mc->{wr} ));
		$text .= " --NOT IMPLEMENTED--" if ( !defined($mc->{ex} ));
	}
	else {
		$text .= sprintf("op not defined");
	}

	return $text;
}

sub cpu_reset {
	$programm_counter = 0;

	$engine->reset_cpu();

	$view_programm->text(get_ops_part($programm_counter));
	$view_programm->draw();

	#update status view
	$view_cpu->text($engine->get_cpu_state());
	$view_cpu->draw();

	#update memory view
	$view_memory->text($engine->get_mem_dump());
	$view_memory->draw();

	return;
}

#checkboxes
my %lines_hash = {};

sub checkbox_worker {
	my $obj = shift;
	my $port = $lines_hash{$obj}->{port};
	my $line = $lines_hash{$obj}->{line};
	my $state = $obj->get();

	#TODO get value from lib
	my $port_addr = 0;
	$port_addr = 0x05 if ( $port eq 'A' );
	$port_addr = 0x06 if ( $port eq 'B' );
	$port_addr = 0x07 if ( $port eq 'C' );

	if ( $engine->{tris}->{lc($port)} & (1<<$line) ) {
		#this is input line
		if ( $state ) {
			$engine->{mem}->{$port_addr} |= (1<<$line);
		}
		else {
			$engine->{mem}->{$port_addr} &= ~(1<<$line);
		}

		#update memory view
		$view_memory->text($engine->get_mem_dump());
		$view_memory->draw();
	}
	else {
		#output line dont chang it
		#$obj->toggle();
		$obj->uncheck();
		$cui->status("this pin is output");
	}

	return;
}

sub make_set_view_port {
	my $port_letter = shift||'X';
	my $cfg = shift;
	my $vertical_pos = $cfg->{v_pos}||0;
	my $heigh_line = $cfg->{heigh_line}||7;
	my $low_line = $cfg->{low_line}||0;

	my $i = $heigh_line;
	while ($i >= $low_line) {
		my $cb = $win_ports->add("view_port".lc($port_letter).$i, 'Checkbox',
			-label => 'R'.uc($port_letter).$i,
			-x => (7 - $i) * 8,
			-y => $vertical_pos,
			-onchange => \&checkbox_worker,
			);
		$lines_hash{$cb} = { port => $port_letter, line => $i};
		$i--;
	}
}

sub to_log {
	my $message = shift;
	my $time = localtime();
	my $path = '/tmp/simul.dbg';

	open(STAND_LOG,">>$path");
	printf(STAND_LOG "%s\n", $message);
	close(STAND_LOG);
}

exit 0;
