**free
ctl-opt dftactgrp(*no) actgrp(*new);
// IBM i 7.3 BRMS manual SC41-5345, pp. 391-392.
// Input-only callback. No registration performed by build.
dcl-pi *n;
  operational char(300) const options(*varsize);
end-pi;
dcl-ds header qualified based(p);
  length int(10);
  operation char(1);
  volume char(17);
  device char(10);
  deviceType char(4);
  vol1 char(80);
  hdr1 char(80);
  hdr2 char(80);
  reserved char(24);
end-ds;
dcl-pr getenv pointer extproc('getenv');
  name pointer value options(*string);
end-pr;
dcl-pr udp extpgm('IBPM/IBPMUDP');
  host char(15) const;
  port int(10) const;
  payload char(1024) const;
  result int(10);
end-pr;
dcl-s p pointer;
dcl-s env pointer;
dcl-s envValue char(256) based(env);
dcl-s host char(15);
dcl-s agent varchar(64);
dcl-s runId varchar(128);
dcl-s volume varchar(17);
dcl-s device varchar(10);
dcl-s label varchar(17);
dcl-s stamp timestamp;
dcl-s seq packed(20:0);
dcl-s json char(1024);
dcl-s rc int(10);
dcl-c allowed 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-';
monitor;
  p = %addr(operational);
  if header.length >= 300 and header.operation = 'O';
    // Explicit opt-in per job. Missing configuration means no operation.
    env = getenv('IBPM_HOST');
    if env <> *null;
      host = %str(env: 16);
      env = getenv('IBPM_AGENT');
      if env <> *null;
        agent = %str(env: 65);
        env = getenv('IBPM_RUN_ID');
        if env <> *null;
          runId = %str(env: 129);
          volume = %trim(header.volume);
          device = %trim(header.device);
          // Standard HDR1 file identifier; not necessarily a library name.
          label = %trim(%subst(header.hdr1: 5: 17));
          if agent <> '' and runId <> '' and
             %check(allowed: agent) = 0 and
             %check(allowed: runId) = 0 and
             %check(allowed: volume) = 0 and
             %check(allowed: device) = 0 and
             %check(allowed: label) = 0;
            stamp = %timestamp();
            // Local timestamp as unique-ish sequence for this job/run.
            seq = %dec(%char(stamp:*iso0):20:0);
            json = '{"version":1,"agent":"' + agent +
              '","runId":"' + runId +
              '","sequence":' + %trim(%char(seq)) +
              ',"timestamp":"' + %char(stamp:*iso) +
              '","source":"BRMS","event":"TAPE_FILE_ACCESS"' +
              ',"volume":"' + volume + '","device":"' + device +
              '","fileLabel":"' + label + '"}';
            udp(host: 5514: json: rc);
          endif;
        endif;
      endif;
    endif;
  endif;
on-error;
  // Monitoring is best effort. Never deliberately send an escape message.
endmon;
*inlr = *on;
