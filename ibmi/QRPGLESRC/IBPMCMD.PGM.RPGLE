**free
ctl-opt dftactgrp(*no) actgrp(*new);
// RTVC0100: input only. Never change command processing.
dcl-ds rtvc qualified template;
  exitName char(20);
  formatName char(8);
  commandName char(10);
  libraryName char(10);
  reserved char(2);
  timing char(1);
  unicodeFlag char(1);
  originalOffset int(10);
  originalLength int(10);
  replacementOffset int(10);
  replacementLength int(10);
  proxyOffset int(10);
  proxyCount int(10);
end-ds;
dcl-pi *n;
  // Non-CONST permits pointer arithmetic; never write to caller storage.
  header likeds(rtvc) options(*varsize);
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
dcl-ds jobInfo psds qualified;
  name char(10) pos(244);
  user char(10) pos(254);
  number char(6) pos(264);
end-ds;
dcl-s cmdPtr pointer;
dcl-s cmdBytes char(32702) based(cmdPtr);
dcl-s cmd varchar(32702);
dcl-s cmdOffset int(10);
dcl-s cmdLength int(10);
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
dcl-s groupName varchar(10);
dcl-s submitMode varchar(32);
dcl-s scheduleTime varchar(32);
dcl-s json char(1024);
dcl-c allowed 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-#$@*';
monitor;
  if header.exitName = 'QIBM_QCA_RTV_COMMAND' and
     header.formatName = 'RTVC0100' and
     header.commandName = 'STRBKUBRM' and
     header.libraryName = 'QBRM' and
     header.timing = '0' and header.unicodeFlag = '0';
    // Observe the effective command if a change exit replaced it.
    cmdOffset = header.originalOffset;
    cmdLength = header.originalLength;
    if header.replacementLength > 0;
      cmdOffset = header.replacementOffset;
      cmdLength = header.replacementLength;
    endif;
    if cmdOffset >= 76 and cmdOffset <= 131072 and
       cmdLength > 0 and cmdLength <= 32702;
      cmdPtr = %addr(header) + cmdOffset;
      cmd = %subst(cmdBytes:1:cmdLength);
      submitMode = keywordValue(cmd:'SBMJOB');
      scheduleTime = keywordValue(cmd:'SCDTIME');
      // Missing or unknown submit modes are deliberately not starts.
      if submitMode = '*NO' and
         (scheduleTime = '' or scheduleTime = '*IMMED');
        groupName = '';
        if %len(keywordValue(cmd:'CTLGRP')) <= 10;
          groupName = keywordValue(cmd:'CTLGRP');
        endif;
        if groupName <> '' and %check(allowed:groupName) = 0;
          cfg(host:port:agent:rc);
          if rc = 0 and %check(allowed:%trim(agent)) = 0;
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
                '","source":"BRMS","event":"CONTROL_GROUP_START"' +
                ',"controlGroup":"' + groupName +
                '","controlGroupType":"*BKU","exitFormat":"RTVC0100"' +
                ',"submitMode":"*NO","job":{"name":"' +
                %trim(jobInfo.name) + '","user":"' +
                %trim(jobInfo.user) + '","number":"' +
                %trim(jobInfo.number) + '"}}';
              udp(host:port:json:rc);
            endif;
          endif;
        endif;
      endif;
    endif;
  endif;
on-error;
  // Monitoring is best effort.
endmon;
*inlr = *on;

// Read only top-level keywords from the analyzer's normalized CL text.
// Ignore parentheses and keyword-looking text inside quoted values.
dcl-proc keywordValue;
  dcl-pi *n varchar(32);
    inputText varchar(32702) const;
    keyword char(10) const;
  end-pi;
  dcl-s idx int(10);
  dcl-s tokenStart int(10);
  dcl-s valueStart int(10);
  dcl-s depth int(10);
  dcl-s quoted ind;
  dcl-s ch char(1);
  dcl-s token varchar(32);
  dcl-s val varchar(32);
  dcl-s matched ind;
  dcl-s n int(10);
  n = %len(inputText);
  idx = 1;
  // Skip qualified command name.
  dow idx <= n;
    if %subst(inputText:idx:1) = ' ';
      leave;
    endif;
    idx += 1;
  enddo;
  dow idx <= n;
    if %subst(inputText:idx:1) = ' ';
      idx += 1;
      iter;
    endif;
    tokenStart = idx;
    dow idx <= n;
      ch = %subst(inputText:idx:1);
      if ch = '(' or ch = ' ';
        leave;
      endif;
      idx += 1;
    enddo;
    token = '';
    if idx - tokenStart <= 32 and idx > tokenStart;
      token = %subst(inputText:tokenStart:idx-tokenStart);
    endif;
    dow idx <= n;
      if %subst(inputText:idx:1) <> ' ';
        leave;
      endif;
      idx += 1;
    enddo;
    if idx > n;
      leave;
    endif;
    if %subst(inputText:idx:1) <> '(';
      return '';
    endif;
    matched = %xlate('abcdefghijklmnopqrstuvwxyz':
                     'ABCDEFGHIJKLMNOPQRSTUVWXYZ':token) = %trim(keyword);
    idx += 1;
    valueStart = idx;
    depth = 1;
    quoted = *off;
    dow idx <= n;
      ch = %subst(inputText:idx:1);
      select;
      when ch = '''';
        // Doubled quotes toggle twice, preserving quoted state.
        quoted = not quoted;
      when not quoted and ch = '(';
        depth += 1;
      when not quoted and ch = ')';
        depth -= 1;
        if depth = 0;
          leave;
        endif;
      endsl;
      idx += 1;
    enddo;
    if depth <> 0;
      return '';
    endif;
    if matched;
      if idx - valueStart > 32 or idx = valueStart;
        return '';
      endif;
      val = %trim(%subst(inputText:valueStart:idx-valueStart));
      if %len(val) >= 2;
        if %subst(val:1:1) = '''' and
           %subst(val:%len(val):1) = '''';
          if %len(val) = 2;
            return '';
          endif;
          val = %subst(val:2:%len(val)-2);
        endif;
      endif;
      return %xlate('abcdefghijklmnopqrstuvwxyz':
                    'ABCDEFGHIJKLMNOPQRSTUVWXYZ':val);
    endif;
    idx += 1;
  enddo;
  return '';
end-proc;
