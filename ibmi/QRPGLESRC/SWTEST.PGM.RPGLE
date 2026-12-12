**free
ctl-opt dftactgrp(*no) actgrp(*new);
// Standalone UDP smoke test; accepts a collector IPv4 address.
dcl-pi *n;
  host char(15) const;
end-pi;
dcl-pr udp extpgm('IBPM/IBPMUDP');
  host char(15) const;
  port int(10) const;
  payload char(1024) const;
  result int(10);
end-pr;
dcl-s json char(1024);
dcl-s rc int(10);
dcl-pr utcClock extpgm('IBPM/IBPMUTC');
  stamp timestamp;
  result int(10);
end-pr;
dcl-s stamp timestamp;
dcl-s isoStamp char(27);
dcl-s seq packed(20:0);
// Generate a synthetic event without invoking BRMS or reading PGMDTA.
utcClock(stamp:rc);
            if rc <> 0;
              dsply 'IBPM UTC clock failed';
              *inlr = *on;
              return;
            endif;
            // ISO 8601 UTC.
            isoStamp = %char(%date(stamp):*iso) + 'T' +
              %xlate('.':':':%char(%time(stamp):*hms)) + '.' +
              %subst(%char(stamp):21:6) + 'Z';
seq = %dec(%char(%date(stamp):*iso0) +
           %char(%time(stamp):*hms0) +
           %subst(%char(stamp):21:6):20:0);
json = '{"version":1,"agent":"IBMI-TEST","runId":"test",' +
       '"sequence":"' + %trim(%char(seq)) +
       '","timestamp":"' + isoStamp +
       '","source":"AGENT","event":"AGENT_TEST"}';
udp(host: 5514: json: rc);
// Local send success does not acknowledge receipt by the collector.
if rc = 0;
  dsply 'IBPM datagram accepted by local TCP/IP';
else;
  dsply 'IBPM UDP send failed';
endif;
*inlr = *on;
