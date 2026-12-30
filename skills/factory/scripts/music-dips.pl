# music-dips.pl <48 kHz stereo 16 bit wav>: the gate before any music goes to the creator. Lists every fall of more than 5 dB within 2 s; exit 1 if there is one
# outside the last 8 s. Each listed place needs a reason (the end of a song) or a cure.
use strict; my $f=$ARGV[0]; open my $F,"<:raw",$f or die; read $F,my $h,200; my $p=index($h,"data")+8; my $n=int(((-s $f)-$p)/192000); my(@l,$bad);
for my $s(0..$n-1){ seek $F,$p+$s*192000,0; read $F,my $b,192000; my @x=unpack("(s<x2)*",$b); my $e=0; $e+=$_*$_ for @x; $l[$s]=10*log($e/@x/32768**2+1e-10)/log(10) }
for my $s(2..$n-1){ my $d=$l[$s]-$l[$s-2]; next if $d>=-5; printf "%d:%02d %.1f -> %.1f\n",$s/60,$s%60,$l[$s-2],$l[$s]; $bad=1 if $s<$n-8 } print $bad?"DIPS\n":"even\n"; exit($bad?1:0);
