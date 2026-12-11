**free
ctl-opt dftactgrp(*no) actgrp(*new);
// Read collector settings from the registered exit program data (PGMDTA).
// Return 0 on success, -1 on missing or invalid configuration.
dcl-pi *n;
  host char(15);
  port int(10);
  agent char(64);
  result int(10);
end-pi;
// Standard IBM i API error-code receiver.
dcl-ds err qualified inz;
  provided int(10) inz(16);
  available int(10);
  id char(7);
  reserved char(1);
end-ds;
dcl-pr retrieve extpgm('QUSRTVEI');
  handle char(16) const;
  receiver char(32767) options(*varsize);
  size int(10) const;
  format char(8) const;
  point char(20) const;
  pointFormat char(8) const;
  number int(10) const;
  criteria int(10) const;
  error likeds(err);
end-pr;
dcl-pr status extpgm('QWCRSSTS');
  receiver char(80);
  size int(10) const;
  format char(8) const;
  resetOption char(10) const;
  error likeds(err);
end-pr;
// Registration information receiver and individual entry layout.
dcl-ds receiver qualified;
  returned int(10);
  available int(10);
  continuation char(16);
  first int(10);
  count int(10);
  entrySize int(10);
  rest char(32731);
end-ds;
dcl-ds entry qualified based(ep);
  nextOffset int(10);
  point char(20);
  format char(8);
  registered char(1);
  complete char(1);
  reserved char(2);
  number int(10);
  program char(10);
  library char(10);
  ccsid int(10);
  dataOffset int(10);
  dataLength int(10);
end-ds;
dcl-s ep pointer;
dcl-s handle char(16) inz(*blanks);
dcl-s offset int(10);
dcl-s i int(10);
dcl-s pageIndex int(10);
dcl-s found int(10);
dcl-s raw varchar(2048);
dcl-s token varchar(2048);
dcl-s key varchar(32);
dcl-s val varchar(2048);
dcl-s sep int(10);
dcl-s equalsPos int(10);
dcl-s sys char(80);
dcl-s hostSeen ind;
dcl-s portSeen ind;
dcl-s agentSeen ind;
dcl-s valid ind inz(*on);
dcl-c digits '0123456789';
dcl-c names 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-';
host = *blanks;
agent = *blanks;
port = 5514;
result = -1;
monitor;
  // Follow continuation handles, with a bounded number of API calls.
  for pageIndex = 1 to 64;
    err.available = 0;
    retrieve(handle: receiver: %size(receiver): 'EXTI0200':
      'QIBM_A1A_TAPE_INF': 'MEDI0100': -1: 0: err);
    if err.available > 0 or receiver.returned < 36 or
       receiver.returned > %size(receiver);
      return;
    endif;
    offset = receiver.first;
    for i = 1 to receiver.count;
      if offset < 36 or offset > receiver.returned - 72;
        return;
      endif;
      // Locate our own registration; leave other exit programs untouched.
      ep = %addr(receiver) + offset;
      if entry.complete = '1' and entry.program = 'IBPMEXIT'
         and entry.library = 'IBPM';
        found += 1;
        if found > 1 or entry.dataLength < 1 or
           entry.dataLength > 2048 or entry.dataOffset < 36 or
           entry.dataOffset > receiver.returned - entry.dataLength;
          return;
        endif;
        // Initial implementation supports explicitly registered CCSID 37.
        // Convert from fixed EBCDIC 37 to the job CCSID using RPG assignment.
        if entry.ccsid <> 37;
          return;
        endif;
        raw = decode37(%subst(receiver: entry.dataOffset + 1:
                             entry.dataLength));
      endif;
      offset = entry.nextOffset;
    endfor;
    handle = receiver.continuation;
    if handle = *blanks;
      leave;
    endif;
  endfor;
  if handle <> *blanks or found <> 1;
    return;
  endif;
  // Parse semicolon-separated KEY=VALUE settings; reject duplicates.
  raw = %trim(raw);
  dow raw <> '';
    sep = %scan(';': raw);
    if sep = 0;
      token = raw;
      raw = '';
    else;
      token = %subst(raw: 1: sep - 1);
      raw = %subst(raw: sep + 1);
    endif;
    equalsPos = %scan('=': token);
    if equalsPos < 2;
      return;
    endif;
    key = %xlate('abcdefghijklmnopqrstuvwxyz':
                 'ABCDEFGHIJKLMNOPQRSTUVWXYZ':
                 %trim(%subst(token:1:equalsPos-1)));
    val = %trim(%subst(token:equalsPos+1));
    select;
    when key = 'HOST' and not hostSeen;
      if %len(val) > 15 or val = '' or
         %check(digits + '.':val) <> 0;
        return;
      endif;
      host = val;
      hostSeen = *on;
    when key = 'PORT' and not portSeen;
      if val = '' or %len(val) > 5 or %check(digits:val) <> 0;
        return;
      endif;
      port = %int(val);
      if port < 1 or port > 65535;
        return;
      endif;
      portSeen = *on;
    when key = 'AGENT' and not agentSeen;
      if %len(val) > 64 or %check(names:val) <> 0;
        return;
      endif;
      agent = val;
      agentSeen = *on;
    other;
      return;
    endsl;
  enddo;
  if not hostSeen;
    return;
  endif;
  // When AGENT is omitted, obtain the local system name.
  if agent = *blanks;
    err.available = 0;
    status(sys: %size(sys): 'SSTS0100': '*NO': err);
    if err.available > 0;
      return;
    endif;
    agent = %trim(%subst(sys:17:8));
  endif;
  if agent <> *blanks and %check(names:%trim(agent)) = 0;
    result = 0;
  endif;
on-error;
  result = -1;
endmon;
*inlr = *on;
return;

dcl-proc decode37;
  dcl-pi *n varchar(2048);
    input varchar(2048) const;
  end-pi;
  dcl-s encoded char(2048) ccsid(37);
  dcl-s bytes char(2048) ccsid(*hex);
  // Copy raw bytes without conversion, then convert to job CCSID.
  bytes = input;
  %subst(encoded:1:%len(input)) = %subst(bytes:1:%len(input));
  return %trim(encoded);
end-proc;
