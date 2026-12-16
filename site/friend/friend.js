// 친구 초대 링크가 여는 페이지: 누가 초대했는지를 보여 주고, 앱으로
// 보낸다. 친구는 앱에서만 맺는다. 초대의 표는 /invite처럼 주소의 # 뒤에 질의 문자열로
// 있어(#f=표) 서버 기록에 남지 않고, 안드로이드에서는 그 문자열이 그대로 Play 설치
// 리퍼러로 넘어간다. Supabase 주소와 공개 키는 /site-config.js에서 온다.
(function () {
  'use strict';

  // 화면에 보이는 문장은 모두 여기에 있다.
  var TEXT = {
    invitedBy: function (name) { return name ? name + '님이 친구 초대를 보냈어요' : '친구 초대가 왔어요'; },
    lead: '술결 앱에서 친구가 되면 서로의 술 기록을 볼 수 있어요.',
    open: '앱에서 친구 맺기', getApp: '술결 앱 받기',
    goneTitle: '초대를 찾지 못했어요', goneBody: '링크가 잘렸거나 기한이 지난 초대예요. 친구에게 링크를 다시 받아 주세요.',
    failTitle: '불러오지 못했어요', failBody: '잠시 후 다시 열어 주세요.',
    desktop: '휴대폰에서 이 링크를 열면 술결 앱으로 이어져요.'
  };

  var APP_STORE_URL = 'https://apps.apple.com/kr/app/id6834264062';
  var PLAY_STORE_URL = 'https://play.google.com/store/apps/details?id=com.fitkle.soolgyul';

  var config = window.SOOLGYUL_SUPABASE || {};
  var fragment = location.hash.replace(/^#/, '');
  var token = new URLSearchParams(fragment).get('f') || '';
  var ua = navigator.userAgent;
  var isAndroid = /Android/i.test(ua);
  var isIOS = /iPhone|iPad|iPod/i.test(ua);

  function byId(id) { return document.getElementById(id); }
  function say(title, body) {
    byId('title').textContent = title;
    byId('body').textContent = body;
  }
  function storeUrl() {
    // 초대는 Play 설치 리퍼러로 새로 깐 앱에 넘어간다.
    if (isAndroid) return PLAY_STORE_URL + '&referrer=' + encodeURIComponent(fragment);
    return isIOS ? APP_STORE_URL : 'https://soolgyul.com/';
  }

  // 앱이 깔려 있으면 이 초대로 바로 열리고, 없으면 스토어로 간다. 안드로이드는 intent
  // 주소가 둘을 한 번에 한다. 아이폰은 앱의 주소(soolgyul://)를 열어 보고, 잠시 뒤에도
  // 이 페이지가 그대로 보이면 앱이 없는 것으로 보고 스토어로 보낸다.
  function wireOpen(button) {
    button.textContent = TEXT.open;
    button.hidden = false;
    if (isAndroid) {
      button.href = 'intent://friend?' + fragment + '#Intent;scheme=soolgyul;package=com.fitkle.soolgyul;' +
        'S.browser_fallback_url=' + encodeURIComponent(storeUrl()) + ';end';
      return;
    }
    button.href = storeUrl();
    if (!isIOS) return;
    button.addEventListener('click', function (event) {
      event.preventDefault();
      var left = false;
      function leaving() { if (document.hidden) left = true; }
      document.addEventListener('visibilitychange', leaving);
      location.href = 'soolgyul://friend?' + fragment;
      setTimeout(function () {
        document.removeEventListener('visibilitychange', leaving);
        if (!left && !document.hidden) location.href = storeUrl();
      }, 1500);
    });
  }

  function shown(invitation) {
    if (!invitation.open) return say(TEXT.goneTitle, TEXT.goneBody);
    say(TEXT.invitedBy(invitation.name), isAndroid || isIOS ? TEXT.lead : TEXT.desktop);
    if (!isAndroid && !isIOS) return;
    wireOpen(byId('open'));
    var store = byId('store');
    store.textContent = TEXT.getApp;
    store.href = storeUrl();
    store.hidden = false;
  }

  if (!token || !config.url) return say(TEXT.goneTitle, TEXT.goneBody);
  fetch(config.url + '/functions/v1/friends/invite?token=' + encodeURIComponent(token), {
    headers: { apikey: config.key, Authorization: 'Bearer ' + config.key }
  }).then(function (response) {
    if (!response.ok) throw new Error(String(response.status));
    return response.json();
  }).then(shown, function () { say(TEXT.failTitle, TEXT.failBody); });
})();
