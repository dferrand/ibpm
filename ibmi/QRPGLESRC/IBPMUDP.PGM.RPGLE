**free
ctl-opt dftactgrp(*no) actgrp(*new) bnddir('QC2LE');
// Best effort IPv4 UDP. IBM i BSD 4.3 sockaddr layout.
dcl-pi *n;
  host char(15) const;
  port int(10) const;
  payload char(1024) const;
  result int(10);
end-pi;
// Native ILE C socket interfaces; no PASE process is required.
dcl-pr sock int(10) extproc('socket');
  family int(10) value;
  kind int(10) value;
  protocol int(10) value;
end-pr;
dcl-pr fcntl int(10) extproc('fcntl');
  fd int(10) value;
  cmd int(10) value;
  arg int(10) value options(*nopass);
end-pr;
dcl-pr inetAddr uns(10) extproc('inet_addr');
  address pointer value options(*string);
end-pr;
dcl-pr sendTo int(10) extproc('sendto');
  fd int(10) value;
  buffer pointer value;
  length int(10) value;
  flags int(10) value;
  address pointer value;
  addrLen int(10) value;
end-pr;
dcl-pr closeFd int(10) extproc('close');
  fd int(10) value;
end-pr;
// IPv4 destination address passed to sendto().
dcl-ds dest qualified inz;
  family uns(5);
  port uns(5);
  address uns(10);
  zero char(8);
end-ds;
dcl-s fd int(10) inz(-1);
dcl-s flags int(10);
dcl-s rc int(10);
dcl-s utf8 varchar(4096) ccsid(1208);
dcl-s wire char(4096) ccsid(1208);
result = -1;
monitor;
  if port > 0 and port <= 65535 and %trim(payload) <> '';
    dest.family = 2;
    // IBM i native integer byte order is network byte order.
    dest.port = port;
    dest.address = inetAddr(%trim(host));
    dest.zero = *loval;
    if dest.address <> 4294967295 and dest.address <> 0;
      // Convert job-CCSID JSON to UTF-8 and send only its actual bytes.
      utf8 = %trimr(payload);
      wire = utf8;
      fd = sock(2: 2: 0);
      if fd >= 0;
        // Request nonblocking operation before sending the datagram.
        flags = fcntl(fd: 6);
        if flags >= 0;
          if %bitand(flags: 128) = 0;
            flags += 128;
          endif;
          if fcntl(fd: 7: flags) = 0;
            rc = sendTo(fd: %addr(wire): %len(utf8): 0:
                        %addr(dest): %size(dest));
            if rc = %len(utf8);
              result = 0;
            endif;
          endif;
        endif;
      endif;
    endif;
  endif;
on-error;
  result = -1;
endmon;
// Release the socket even when the send or configuration failed.
if fd >= 0;
  monitor;
    rc = closeFd(fd);
  on-error;
    result = -1;
  endmon;
endif;
*inlr = *on;
