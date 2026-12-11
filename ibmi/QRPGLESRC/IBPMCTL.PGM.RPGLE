**free
ctl-opt dftactgrp(*no) actgrp(*new);
// BRMS backup item exit: six parameters, CTLO0100 binary action.
dcl-pi *n;
  groupName char(10) const;
  groupType char(4) const;
  spaceName char(20) const;
  spaceFormat char(8) const;
  controlFormat char(8) const;
  action int(10);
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
dcl-ds apiError qualified;
  provided int(10) inz(16);
  available int(10);
  exceptionId char(7);
  reserved char(1);
end-ds;
dcl-ds info qualified;
  entryCount int(10);
  infoLength int(10);
  startKey char(4);
  endKey char(4);
  firstOffset int(10);
  completionType char(1);
  completionStatus char(1);
  completionMessage char(7);
end-ds;
// Retrieve only the fixed header via the native user space API.
dcl-pr readSpace extpgm('QUSRTVUS');
  qualifiedName char(20) const;
  startPos int(10) const;
  dataLength int(10) const;
  data likeds(info);
  errorCode likeds(apiError);
end-pr;
dcl-ds jobInfo psds qualified;
  name char(10) pos(244);
  user char(10) pos(254);
  number char(6) pos(264);
end-ds;
dcl-s host char(15);
dcl-s agent char(64);
dcl-s port int(10);
dcl-s rc int(10);
dcl-s stamp timestamp;
dcl-s isoStamp char(26);
dcl-s seq packed(20:0);
dcl-s runId varchar(128);
dcl-s eventName varchar(32);
dcl-s extra varchar(200);
dcl-s json char(1024);
dcl-c allowed 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-#$@*';
// Always continue processing and request the next callback.
action = 1;
monitor;
  if controlFormat = 'CTLO0100' and groupType = '*BKU' and
     (spaceFormat = 'BKUI0100' or spaceFormat = 'BKUI0200');
    cfg(host:port:agent:rc);
    if rc = 0 and %check(allowed:%trim(groupName)) = 0;
      clear info;
      apiError.available = 0;
      if spaceFormat = 'BKUI0100';
        readSpace(spaceName:1:20:info:apiError);
        eventName = 'CONTROL_GROUP_ITEMS_PROCESSED';
      else;
        readSpace(spaceName:1:29:info:apiError);
        // Report raw completion fields; do not infer success.
        eventName = 'CONTROL_GROUP_COMPLETION';
      endif;
      if apiError.available = 0 and info.entryCount >= 0;
        extra = ',"entryCount":' + %trim(%char(info.entryCount));
        if spaceFormat = 'BKUI0200';
          if %check(allowed:info.completionType) = 0 and
             %check(allowed:info.completionStatus) = 0;
            extra += ',"completionType":"' + info.completionType +
                     '","completionStatus":"' + info.completionStatus + '"';
          endif;
          if %trim(info.completionMessage) <> '' and
             %check(allowed:%trim(info.completionMessage)) = 0;
            extra += ',"completionMessage":"' +
                     %trim(info.completionMessage) + '"';
          endif;
        endif;
        stamp = %timestamp();
        runId = %trim(jobInfo.number) + '-' + %trim(jobInfo.user) +
          '-' + %trim(jobInfo.name) + '-' + %char(%date(stamp):*iso0);
        isoStamp = %char(%date(stamp):*iso) + 'T' +
          %xlate('.':':':%char(%time(stamp):*hms)) + '.' +
          %subst(%char(stamp):21:6);
        seq = %dec(%char(%date(stamp):*iso0) +
          %char(%time(stamp):*hms0) + %subst(%char(stamp):21:6):20:0);
        if %check(allowed:runId) = 0;
          json = '{"version":1,"agent":"' + %trim(agent) +
            '","runId":"' + runId + '","sequence":"' +
            %trim(%char(seq)) + '","timestamp":"' + isoStamp +
            '","source":"BRMS","event":"' + eventName +
            '","controlGroup":"' + %trim(groupName) +
            '","controlGroupType":"*BKU","exitFormat":"' + spaceFormat +
            '","job":{"name":"' + %trim(jobInfo.name) +
            '","user":"' + %trim(jobInfo.user) +
            '","number":"' + %trim(jobInfo.number) + '"}' + extra + '}';
          udp(host:port:json:rc);
        endif;
      endif;
    endif;
  endif;
on-error;
  // Notification errors must not change the BRMS continuation action.
endmon;
*inlr = *on;
