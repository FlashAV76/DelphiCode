// Delphi Code AI Chat - JavaScript logic
// This file is the script portion extracted from CnDelphiCodeChat.html
// for easier editing during development.

var msgCount = 0;
var autoScroll = true;
var msgDiv = document.getElementById('messages');
var lastMsgId = '';
var streamingMsgId = '';

msgDiv.addEventListener('scroll', function() {
  var threshold = 50;
  autoScroll = (msgDiv.scrollHeight - msgDiv.scrollTop - msgDiv.clientHeight) < threshold;
  var btn = document.getElementById('scrollBtn');
  if (btn) btn.style.display = autoScroll ? 'none' : 'block';
});

function scrollToBottom() {
  msgDiv.scrollTop = msgDiv.scrollHeight;
}

function escapeHTML(s) {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

function renderMarkdown(text) {
  if (!text) return '';
  var html = escapeHTML(text);
  var blocks = [];
  html = html.replace(/```(\w*)\n?([\s\S]*?)```/g, function(m, l, c) {
    blocks.push('<pre><code class="language-' + l + '">' + c + '</code></pre>');
    return '\u0001' + (blocks.length - 1);
  });
  html = html.replace(/`([^`]+)`/g, '<code>$1</code>');
  html = html.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
  html = html.replace(/\*([^*]+)\*/g, '<em>$1</em>');
  html = html.replace(/\n/g, '<br>');
  html = html.replace(/\u0001(\d+)/g, function(m, i) { return blocks[i]; });
  return html;
}

function appendMessage(role, content, isDelta, images, extraClass) {
  if (!isDelta || !streamingMsgId) {
    var div = document.createElement('div');
    div.className = 'msg msg-' + role + (extraClass ? (' ' + extraClass) : '');
    msgCount++;
    div.id = 'msg-' + msgCount;
    lastMsgId = div.id;
    var bubble = document.createElement('div');
    bubble.className = 'bubble';
    bubble.innerHTML = renderMarkdown(content);
    if (images && images.length) {
      for (var i = 0; i < images.length; i++) {
        var img = document.createElement('img');
        img.src = images[i];
        img.className = 'attach-img';
        img.addEventListener('click', function() {
          window.open(this.src, '_blank');
        });
        bubble.appendChild(img);
      }
    }
    div.appendChild(bubble);
    msgDiv.appendChild(div);
    streamingMsgId = isDelta ? lastMsgId : '';
  } else {
    var el = document.getElementById(streamingMsgId);
    if (el) {
      var bubble = el.querySelector('.bubble');
      if (bubble) bubble.innerHTML = renderMarkdown(content);
    }
  }
  if (autoScroll) scrollToBottom();
}

function appendThinking(text, isDelta, rid) {
  var line = null;
  if (rid && rid !== '') {
    line = document.getElementById('thinking-' + rid);
  } else {
    line = document.getElementById('thinking-line');
  }
  if (!line) {
    line = document.createElement('div');
    if (rid && rid !== '') {
      line.id = 'thinking-' + rid;
    } else {
      line.id = 'thinking-line';
    }
    line.className = 'thinking';
    var head = document.createElement('div');
    head.className = 'thinking-head';
    head.textContent = 'Thinking...';
    head.addEventListener('click', function() {
      line.classList.toggle('collapsed');
    });
    line.appendChild(head);
    line._detail = document.createElement('div');
    line._detail.className = 'thinking-detail';
    line.appendChild(line._detail);
    msgDiv.appendChild(line);
  }
  // isDelta=true: append a streamed chunk; isDelta=false: replace with a full
  // snapshot (polling backends resend the whole text on each poll).
  line._detail.textContent = isDelta ? line._detail.textContent + text : text;
  if (line.classList.contains('collapsed')) line.classList.remove('collapsed');
  if (autoScroll) scrollToBottom();
}

function updateThinking(text) {
  var el = document.getElementById('thinking-line');
  if (el) el.textContent = '🧠 ' + text;
}

function resetThinking() {
  var l = document.getElementById('thinking-line');
  if (l) {
    l._detail.textContent = '';
    if (l.classList.contains('collapsed')) l.classList.remove('collapsed');
  }
}

function clearChat() {
  msgDiv.innerHTML = '';
  msgCount = 0;
  lastMsgId = '';
  streamingMsgId = '';
}

function setStatus(text) {
  var sb = document.getElementById('statusBar');
  if (sb) sb.textContent = text;
}
