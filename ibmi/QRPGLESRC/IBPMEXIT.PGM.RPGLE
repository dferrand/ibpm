**free
ctl-opt dftactgrp(*no) actgrp(*new);
// IBM i 7.3 BRMS manual SC41-5345, pp. 391-392.
// Input-only callback. No registration performed by build.
// MEDI0100 input layout; preserve field order and binary sizes.
dcl-ds mediaFormat qualified template;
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
dcl-pi *n;
  header likeds(mediaFormat) const options(*varsize);
end-pi;
dcl-pr cfg extpgm('IBPM/IBPMCFG');
  host char(15);
  port int(10);
  agent char(64);
  result int(10);
end-pr;
dcl-pr udp extpgm('IBPM/IBPMUDP');
  host char(15) const;
  port int(10) const;
  payload char(1024) const;
  result int(10);
end-pr;
dcl-s host char(15);
dcl-s agent char(64);
dcl-s port int(10);
// Qualified identity of the job executing this callback.
dcl-ds jobInfo psds qualified;
  name char(10) pos(244);
  user char(10) pos(254);
  number char(6) pos(264);
end-ds;
dcl-s runId varchar(128);
dcl-s volume varchar(17);
dcl-s device varchar(10);
dcl-s label varchar(17);
dcl-s fileSeq char(4);
dcl-s fileSection char(4);
dcl-s tapeMeta varchar(100);
dcl-pr utcClock extpgm('IBPM/IBPMUTC');
  stamp timestamp;
  result int(10);
end-pr;
dcl-s stamp timestamp;
dcl-s isoStamp char(27);
dcl-s seq packed(20:0);
dcl-s json char(1024);
dcl-s rc int(10);
dcl-c allowed 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-';
monitor;
  // Report output tape access, not successful completion of a save.
  if header.length >= 300 and header.operation = 'O';
    cfg(host: port: agent: rc);
    if rc = 0;
          utcClock(stamp:rc);
          if rc <> 0;
            *inlr = *on;
            return;
          endif;
          // Provisional correlation key: qualified job and UTC date.
          runId = %trim(jobInfo.number) + '-' + %trim(jobInfo.user) + '-' + %trim(jobInfo.name) + '-' + %char(%date(stamp):*iso0);
          // VOL1 positions 5-10 contain the six-character volume serial.
          // Do not substitute the file identifier when VOL1 is unavailable.
          volume = '';
          if %subst(header.vol1:1:4) = 'VOL1';
            volume = %trim(%subst(header.vol1:5:6));
          endif;
          device = %trim(header.device);
          // Standard HDR1 file identifier; not necessarily a library name.
          label = %trim(%subst(header.hdr1: 5: 17));
          // HDR1 file section and sequence numbers.
          tapeMeta = '';
          if %subst(header.hdr1:1:4) = 'HDR1';
            fileSection = %subst(header.hdr1:28:4);
            fileSeq = %subst(header.hdr1:32:4);
            if %check('0123456789':fileSection) = 0 and
               %check('0123456789':fileSeq) = 0;
              tapeMeta = ',"fileSection":"' + fileSection +
                         '","fileSequence":"' + fileSeq + '"';
            endif;
          endif;
          // Restrict text to a safe subset before constructing JSON.
          if %trim(agent) <> '' and runId <> '' and
             %check(allowed: %trim(agent)) = 0 and
             %check(allowed: runId) = 0 and
             %check(allowed: volume) = 0 and
             %check(allowed: device) = 0 and
             %check(allowed: label) = 0;
            // ISO 8601 UTC.
            isoStamp = %char(%date(stamp):*iso) + 'T' +
              %xlate('.':':':%char(%time(stamp):*hms)) + '.' +
              %subst(%char(stamp):21:6) + 'Z';
            // UTC timestamp as unique-ish sequence for this job/run.
            seq = %dec(%char(%date(stamp):*iso0) + %char(%time(stamp):*hms0) + %subst(%char(stamp):21:6):20:0);
            json = '{"version":1,"agent":"' + %trim(agent) +
              '","runId":"' + runId +
              '","sequence":"' + %trim(%char(seq)) +
              '","timestamp":"' + isoStamp +
              '","source":"BRMS","event":"TAPE_FILE_ACCESS"' +
              ',"job":{"name":"' + %trim(jobInfo.name) +
              '","user":"' + %trim(jobInfo.user) +
              '","number":"' + %trim(jobInfo.number) + '"}' +
              ',"volume":"' + volume + '","device":"' + device +
              '","fileLabel":"' + label + '"' + tapeMeta + '}';
            // Delivery is best effort; do not retry inside the backup job.
            udp(host: port: json: rc);
          endif;
    endif;
  endif;
on-error;
  // Monitoring is best effort. Never deliberately send an escape message.
endmon;
*inlr = *on;
