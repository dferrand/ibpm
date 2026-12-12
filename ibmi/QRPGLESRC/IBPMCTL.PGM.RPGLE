**free
ctl-opt dftactgrp(*no) actgrp(*new);
// BRMS backup item exit: six parameters, CTLO0100 binary action.
dcl-pi *n;
  groupName char(10) const;
  groupType char(4) const;
  spaceName char(20) const;
  spaceFormat char(8) const;
  controlFormat char(8);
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
  startKey int(10);
  endKey int(10);
  firstOffset int(10);
  completionType char(1);
  completionStatus char(1);
  completionMessage char(7);
end-ds;
// BKUI0100 and BKUI0200 use a four-byte backup item type.
dcl-ds item qualified;
  nextOffset int(10);
  entryLength int(10);
  commandOffset int(10);
  commandLength int(10);
  entrySequence int(10);
  itemName char(10);
  itemType char(4);
  aspDevice char(10);
end-ds;
dcl-ds item2 qualified;
  nextOffset int(10);
  entryLength int(10);
  commandOffset int(10);
  commandLength int(10);
  entrySequence int(10);
  itemName char(10);
  itemType char(4);
  aspDevice char(10);
end-ds;
// Retrieve bounded records via the native user space API.
dcl-pr readSpace extpgm('QUSRTVUS');
  qualifiedName char(20) const;
  startPos int(10) const;
  dataLength int(10) const;
  data char(1) options(*varsize);
  errorCode likeds(apiError);
end-pr;
dcl-ds jobInfo psds qualified;
  name char(10) pos(244);
  user char(10) pos(254);
  number char(6) pos(264);
end-ds;
// Raw receiver overlays preserve binary fields without conversion.
dcl-s receiverPtr pointer;
dcl-s receiver char(44) based(receiverPtr);
dcl-s host char(15);
dcl-s agent char(64);
dcl-s port int(10);
dcl-s rc int(10);
dcl-pr utcClock extpgm('IBPM/IBPMUTC');
  stamp timestamp;
  result int(10);
end-pr;
dcl-s stamp timestamp;
dcl-s isoStamp char(27);
dcl-s seq packed(20:0);
dcl-s runId varchar(128);
dcl-s eventName varchar(32);
dcl-s extra varchar(350);
dcl-s baseJson varchar(800);
dcl-s entryOffset int(10);
dcl-s entryIndex int(10);
dcl-s fixedSize int(10);
dcl-s itemExtra varchar(300);
dcl-s statusText varchar(24);
dcl-s json char(1024);
dcl-c allowed 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-#$@*';
// Always continue processing and request the next callback.
controlFormat = 'CTLO0100';
action = 1;
monitor;
  if groupType = '*BKU' and
     (spaceFormat = 'BKUI0100' or spaceFormat = 'BKUI0200');
    cfg(host:port:agent:rc);
    if rc = 0 and %check(allowed:%trim(groupName)) = 0;
      clear info;
      apiError.available = 0;
      if spaceFormat = 'BKUI0100';
        receiverPtr = %addr(info);
        readSpace(spaceName:1:20:receiver:apiError);
        fixedSize = 44;
        eventName = 'CONTROL_GROUP_ITEMS_PROCESSED';
      else;
        receiverPtr = %addr(info);
        readSpace(spaceName:1:29:receiver:apiError);
        fixedSize = 44;
        if info.completionType = 'C';
          eventName = 'CONTROL_GROUP_COMPLETION';
        else;
          eventName = 'CONTROL_GROUP_ITEMS_PROCESSED';
        endif;
      endif;
      if apiError.available = 0 and info.entryCount >= 0;
        extra = ',"entryCount":' + %trim(%char(info.entryCount)) +
          ',"startMessageKey":' + %trim(%char(info.startKey)) +
          ',"endMessageKey":' + %trim(%char(info.endKey));
        statusText = 'UNKNOWN';
        if spaceFormat = 'BKUI0200';
          if %check(allowed:info.completionType) = 0 and
             %check(allowed:info.completionStatus) = 0;
            extra += ',"completionType":"' + info.completionType +
                     '","completionStatus":"' + info.completionStatus + '"';
          endif;
          select;
          when info.completionStatus = 'N';
            statusText = 'NORMAL';
          when info.completionStatus = 'E';
            statusText = 'ERRORS';
          when info.completionStatus = 'F';
            statusText = 'FAILED';
          endsl;
          extra += ',"status":"' + statusText + '"';
          if %trim(info.completionMessage) <> '' and
             %check(allowed:%trim(info.completionMessage)) = 0;
            extra += ',"completionMessage":"' +
                     %trim(info.completionMessage) + '"';
          endif;
        endif;
        utcClock(stamp:rc);
            if rc <> 0;
              *inlr = *on;
              return;
            endif;
        runId = %trim(jobInfo.number) + '-' + %trim(jobInfo.user) +
          '-' + %trim(jobInfo.name) + '-' + %char(%date(stamp):*iso0);
        isoStamp = %char(%date(stamp):*iso) + 'T' +
          %xlate('.':':':%char(%time(stamp):*hms)) + '.' +
          %subst(%char(stamp):21:6) + 'Z';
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
          // Keep the summary even if a subsequent entry cannot be read.
          // Message keys are opaque four-byte values, sent as signed integers.
          baseJson = %trimr(json);
          entryOffset = info.firstOffset;
          for entryIndex = 1 to %min(info.entryCount:1000);
            if entryOffset < 20 or entryOffset > 16777216 - fixedSize;
              leave;
            endif;
            clear item;
            apiError.available = 0;
            if spaceFormat = 'BKUI0100';
              receiverPtr = %addr(item);
              readSpace(spaceName:entryOffset + 1:fixedSize:receiver:apiError);
            else;
              if entryOffset < 29;
                leave;
              endif;
              receiverPtr = %addr(item2);
              readSpace(spaceName:entryOffset + 1:fixedSize:receiver:apiError);
              item.nextOffset = item2.nextOffset;
              item.entryLength = item2.entryLength;
              item.entrySequence = item2.entrySequence;
              item.itemName = item2.itemName;
              item.itemType = item2.itemType;
              item.aspDevice = item2.aspDevice;
            endif;
            if apiError.available <> 0 or item.entryLength < fixedSize;
              leave;
            endif;
            if %check(allowed:%trim(item.itemName)) = 0 and
               %check(allowed:%trim(item.itemType)) = 0 and
               %check(allowed:%trim(item.aspDevice)) = 0;
              itemExtra = ',"entryIndex":' + %trim(%char(entryIndex)) +
                ',"entrySequence":' + %trim(%char(item.entrySequence)) +
                ',"backupItem":"' + %trim(item.itemName) +
                '","backupItemType":"' + %trim(item.itemType) +
                '","aspDevice":"' + %trim(item.aspDevice) + '"';
              json = %subst(baseJson:1:%len(baseJson)-1) + itemExtra + '}';
              udp(host:port:json:rc);
            endif;
            // Offsets are relative to the user space origin.
            if item.nextOffset <= entryOffset;
              leave;
            endif;
            entryOffset = item.nextOffset;
          endfor;
        endif;
      endif;
    endif;
  endif;
on-error;
  // Notification errors must not change the BRMS continuation action.
endmon;
*inlr = *on;
