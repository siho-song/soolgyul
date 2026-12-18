// 공유 링크가 여는 페이지. 휴대폰에서는 장면들이 넘어간다: 첫 장은 그 술의 상세(판정 자리는 예시라고 말풍선이 알려준다), 뒤로 앱 첫 화면의 장면들. 버튼 하나가 화면 아래에 붙어 있다. 앱이 깔려 있으면
// 이 공유으로 바로 열리고, 없으면 스토어로 간다. 페이지는 앱이 깔렸는지 알 수 없어서 버튼 하나가
// 둘을 한다. 안드로이드는 intent 주소가 한 번에 하고(버튼을 눌러야 시작한다), 아이폰은 이 주소를 클립보드에 복사한 뒤(앱을 처음 열 때 읽는다) 앱의 주소(soolgyul://)를
// 열어 보고, 1.5초 뒤에도 이 페이지가 그대로 보이면 앱이 없는 것으로 보고 앱스토어로 보낸다.
// 링크의 표는 주소의 # 뒤에 질의 문자열로 있어(#s=표) 서버 기록에 남지 않고, 안드로이드에서는
// 그 문자열이 그대로 Play 설치 리퍼러로 넘어간다. Supabase 주소와 공개 키는 /site-config.js에서 온다.
(function () {
  'use strict';

  // 화면에 보이는 문장은 모두 여기에 있다.
  var TEXT = {
    desktop: '모바일에서만 지원되는 화면입니다',
    line: '술 한 병이 도착했어요',
    example: '이 판정은 예시예요. 실제로 내 입맛에 맞는지는 앱에서 확인할 수 있어요',
    open: '앱에서 내 취향 확인하기',
    moreTitle: '앱에서 더 많은 기능들을 만나보세요',
    // 앱 첫 화면(온보딩)과 같은 장면들: [윗줄, 제목, 그림].
    slides: [
      ['뭘 마실지 고민될 때', '앱 장바구니, 캡처 사진을 올리면\n내 입에 잘 맞는 순서대로', '/assets/preview_cart.webp'],
      ['이 술, 나랑 맞을까?', '메뉴판이나 라벨을 찍으면\n내 입에 잘 맞는 순서대로', '/assets/preview_menu.webp'],
      ['마신 술을 기록하면', '좋았던 점, 아쉬웠던 점의 이유까지', '/assets/preview_card.webp'],
      ['어려운 술 용어, 검색할 필요 없이', '모르는 단어만 톡 눌러서 확인', '/assets/preview_term.webp'],
      ['결과 카드와 함께 완성되는 테이스팅 노트', '그날의 디테일만 더해 한 잔의 기억으로', '/assets/preview_note.webp']
    ],
    gone: '공유를 찾지 못했어요'
  };

  // 장면 하나가 머무는 시간과, 판정 예시 말풍선이 떠 있는 시간.
  var SLIDE_MS = 5000;
  var TIP_MS = 3000;

  var APP_STORE_URL = 'https://apps.apple.com/kr/app/id6834264062';
  var PLAY_STORE_URL = 'https://play.google.com/store/apps/details?id=com.fitkle.soolgyul';

  var config = window.SOOLGYUL_SUPABASE || {};
  // 링크의 표는 서버가 만든 16자리 16진수다. 그 모양이 아니면 쓰지 않고, 앱과 스토어로 넘기는
  // 주소도 주소창의 # 뒤를 그대로 쓰지 않고 이 표 하나로 다시 만든다.
  var raw = new URLSearchParams(location.hash.replace(/^#/, '')).get('s') || '';
  var token = /^[0-9a-f]{12,32}$/.test(raw) ? raw : '';
  var fragment = 's=' + token;
  var ua = navigator.userAgent;
  var isAndroid = /Android/i.test(ua);
  // 아이패드 Safari는 맥이라고 알려서(Macintosh), 터치가 되는 맥은 아이패드로 본다.
  var isIOS = /iPhone|iPad|iPod/i.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
  var pageUrl = location.origin + location.pathname + '#' + fragment;

  function byId(id) { return document.getElementById(id); }
  // 문장의 \n은 줄바꿈으로 그린다.
  function lines(node, text) {
    text.split('\n').forEach(function (part, i) {
      if (i) node.appendChild(document.createElement('br'));
      node.appendChild(document.createTextNode(part));
    });
  }
  function say(text) {
    byId('line').textContent = text;
    byId('lone').hidden = false;
  }
  function storeUrl() {
    if (isAndroid) return PLAY_STORE_URL + '&referrer=' + encodeURIComponent(fragment);
    return isIOS ? APP_STORE_URL : 'https://soolgyul.com/';
  }
  // 클립보드에 쓰지 못해도(권한, 오래된 브라우저) 스토어로는 간다.
  function copyPageUrl() {
    try {
      return navigator.clipboard.writeText(pageUrl).catch(function () {});
    } catch (error) {
      return Promise.resolve();
    }
  }

  function wireOpen() {
    var button = byId('open');
    button.textContent = TEXT.open;
    byId('bar').hidden = false;
    if (isAndroid) {
      button.href = 'intent://share?' + fragment + '#Intent;scheme=soolgyul;package=com.fitkle.soolgyul;' +
        'S.browser_fallback_url=' + encodeURIComponent(storeUrl()) + ';end';
      return;
    }
    button.href = storeUrl();
    button.addEventListener('click', function (event) {
      event.preventDefault();
      var left = false;
      function leaving() { if (document.hidden) left = true; }
      document.addEventListener('visibilitychange', leaving);
      copyPageUrl();
      location.href = 'soolgyul://share?' + fragment;
      setTimeout(function () {
        document.removeEventListener('visibilitychange', leaving);
        if (!left && !document.hidden) location.href = storeUrl();
      }, 1500);
    });
  }

  // 서버가 준 것만 그린다: drink.name_en, card(name, photo_url, line, place, details).
  // 카톡 카드를 다시 보여주지 않고 그 술의 정보(향, 맛, 가격대, 품종·숙성·원료)를 펼친다.
  function showShare(found) {
    var card = found.card || (found.drink && { name: found.drink.name }) || {};
    byId('name').textContent = card.name || '';
    var en = found.drink && found.drink.name_en;
    if (en) {
      byId('nameEn').textContent = en;
      byId('nameEn').hidden = false;
    }
    byId('spec').textContent = [card.line, card.place].filter(Boolean).join(' · ');
    if (card.photo_url) {
      // 서버는 사진을 Storage 안의 경로(/storage/...)로 준다. 그 경로는 Supabase 주소에 붙인다.
      var photo = card.photo_url.charAt(0) === '/' ? config.url + card.photo_url : card.photo_url;
      var bottle = byId('bottle');
      bottle.style.backgroundImage = 'url("' + encodeURI(photo).replace(/"/g, '%22') + '")';
      bottle.hidden = false;
    }
    var rows = byId('rows');
    (card.details || []).forEach(function (row) {
      var line = document.createElement('div');
      line.className = 'r';
      var label = document.createElement('span');
      label.textContent = row.label;
      var value = document.createElement('div');
      if (row.levels && row.levels.length) {
        row.levels.forEach(function (level) {
          var item = document.createElement('span');
          item.className = 'level';
          var label = document.createElement('b');
          label.textContent = level.label;
          item.appendChild(label);
          for (var i = 1; i <= 5; i++) {
            var dot = document.createElement('i');
            if (i <= level.level) dot.className = 'on';
            item.appendChild(dot);
          }
          value.appendChild(item);
        });
      } else {
        value.textContent = row.text || '';
      }
      line.appendChild(label);
      line.appendChild(value);
      rows.appendChild(line);
    });
    rows.hidden = !rows.children.length;
  }

  // 장면이 5초마다 저절로 넘어간다. 밀거나 누르면 기다림을 다시 시작한다.
  function showSlides() {
    var track = byId('slides');
    var dots = byId('dots');
    // 첫 장은 그 술의 상세(페이지에 있고, 읽지 못했으면 빠진다), 뒤로 앱 첫 화면의 장면들.
    var first = track.children.length;
    var count = first + TEXT.slides.length;
    TEXT.slides.forEach(function (slide, index) {
      var item = document.createElement('li');
      item.setAttribute('aria-roledescription', 'slide');
      item.setAttribute('aria-label', (first + index + 1) + ' / ' + count);
      // 첫 장면에만 머리말이 붙는다.
      if (!index) {
        var cap = document.createElement('p');
        cap.className = 'cap';
        cap.textContent = TEXT.moreTitle;
        item.appendChild(cap);
      }
      var lead = document.createElement('p');
      lead.className = 'lead';
      lead.textContent = slide[0];
      var title = document.createElement('p');
      title.className = 'title';
      lines(title, slide[1]);
      var image = document.createElement('img');
      image.className = 'shot';
      image.src = slide[2];
      image.alt = '';
      image.width = 878;
      image.height = 1404;
      image.loading = 'lazy';
      item.appendChild(lead);
      item.appendChild(title);
      item.appendChild(image);
      track.appendChild(item);
    });
    for (var d = 0; d < count; d++) dots.appendChild(document.createElement('i'));
    if (first) byId('detailSlide').setAttribute('aria-label', '1 / ' + count);
    var timer = null;
    function current() { return Math.round(track.scrollLeft / Math.max(1, track.clientWidth)); }
    function mark() {
      var on = current();
      Array.prototype.forEach.call(dots.children, function (dot, i) { dot.className = i === on ? 'on' : ''; });
    }
    function next() {
      track.scrollTo({ left: ((current() + 1) % count) * track.clientWidth });
    }
    function wait() {
      clearInterval(timer);
      timer = setInterval(next, SLIDE_MS);
    }
    track.addEventListener('scroll', mark, { passive: true });
    ['touchstart', 'wheel'].forEach(function (type) { track.addEventListener(type, wait, { passive: true }); });
    track.addEventListener('click', function () { next(); wait(); });
    mark();
    wait();
  }

  // 판정 자리가 예시라는 말풍선은 잠깐 보였다가 접힌다.
  function showTip() {
    var tip = byId('example');
    tip.textContent = TEXT.example;
    setTimeout(function () { tip.classList.add('gone'); }, TIP_MS);
  }

  function opened(found) {
    if (found && found.card || found && found.drink) showShare(found);
    else byId('detailSlide').remove();
    showTip();
    showSlides();
    byId('found').hidden = false;
    wireOpen();
  }

  if (!isAndroid && !isIOS) return say(TEXT.desktop);
  if (!token || !config.url) return say(TEXT.gone);
  // 없어진 링크는 그렇게 말하고, 읽기가 실패해도 앱은 열 수 있게 둔다.
  fetch(config.url + '/functions/v1/friends/share?token=' + encodeURIComponent(token), {
    headers: { apikey: config.key, Authorization: 'Bearer ' + config.key }
  }).then(function (response) {
    if (!response.ok) throw new Error(String(response.status));
    return response.json();
  }).then(function (found) {
    if (found.open) opened(found); else say(TEXT.gone);
  }, function () { opened(null); });
})();
