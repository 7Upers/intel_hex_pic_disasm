#!/usr/bin/perl

use strict;
use warnings;

use Term::ANSIColor;

my $row = {
	id => 3,
	name => 'test',
	enabled => 1
};

print sprintf("%-10s %-32s %-10s\n",
  $row->{id},
  $row->{name},
  ($row->{enabled} ? colored(sprintf("%-10s", 'Enabled'), 'GREEN') : 'Disabled'),
);


exit 0;
