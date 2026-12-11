**free
ctl-opt dftactgrp(*no) actgrp(*new);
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
dcl-s stamp timestamp;
dcl-s seq packed(20:0);
stamp = %timestamp();
seq = %dec(%char(stamp:*iso0):20:0);
json = '{"version":1,"agent":"IBMI-TEST","runId":"test",' +
       '"sequence":' + %trim(%char(seq)) +
       ',"timestamp":"' + %char(stamp:*iso) +
       '","source":"AGENT","event":"AGENT_TEST"}';
udp(host: 5514: json: rc);
if rc = 0;
  dsply 'IBPM datagram accepted by local TCP/IP';
else;
  dsply 'IBPM UDP send failed';
endif;
*inlr = *on;
