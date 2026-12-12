**free
ctl-opt dftactgrp(*no) actgrp(*new) bnddir('QC2LE');
// Native UTC system clock, not the independently adjustable software clock.
dcl-pi *n;
  stamp timestamp;
  result int(10);
end-pi;
dcl-ds tv qualified inz;
  seconds int(10);
  micros int(10);
end-ds;
dcl-pr getUtc int(10) extproc('gettimeofday');
  timeval pointer value;
  timezone pointer value;
end-pr;
result = -1;
monitor;
  if getUtc(%addr(tv):*null) = 0 and
     tv.micros >= 0 and tv.micros < 1000000;
    stamp = %timestamp('1970-01-01-00.00.00.000000') +
      %seconds(tv.seconds) + %mseconds(tv.micros);
    result = 0;
  endif;
on-error;
  result = -1;
endmon;
*inlr = *on;
return;
