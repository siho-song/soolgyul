// 같이 마실 술의 웹 참여 페이지: 초대장 → 닉네임과 성인 확인 → 술 고르기 →
// 결과. 무엇을 보여 줄지는 gathering 함수가 정하고 여기서는 그리기만 한다.
// 초대의 표는 /claim처럼 주소의 # 뒤에 질의 문자열로 있어(#g=표) 서버 기록에 남지
// 않고, 안드로이드에서는 그 문자열이 그대로 Play 설치 리퍼러로 넘어간다. 손님의 자리 열쇠는
// 이 브라우저에만 둔다. Supabase 주소와 공개 키는 /site-config.js에서 온다.
(function () {
  'use strict';

  // 화면에 보이는 문장은 모두 여기에 있다.
  var TEXT = {
    invitedBy: function (host) { return host ? host + '님이 초대했어요' : '초대장이 왔어요'; },
    inviteLead: '취향만 고르면 우리 술궁합이랑 딱 맞는 술을 찾아드려요.',
    alreadyIn: function (names) { return names.join(' · ') + '님이 먼저 입맛을 넣었어요'; },
    // 링크를 복사하거나 공유할 때 링크 앞에 붙는 글.
    shareText: function (host, date) {
      return date ? date + '에 뭐 마실지 입맛 맞춰봐요. 15초면 우리 1등 술이 나와요.'
        : (host ? host + '님이 ' : '') + '술궁합을 맞춰보자고 했어요. 15초면 같이 마실 1등 술이 나와요.';
    },
    when: '언제', what: '무엇을',
    kinds: { whisky: '위스키', wine: '와인', sake: '사케' },
    joinWeb: '앱 없이 15초 만에 참여', openApp: '앱에서 열기', getApp: '술결 앱 받기',
    closedTitle: '마감된 모임이에요', closedBody: '이 초대로는 더 들어올 수 없어요.',
    fullTitle: '자리가 다 찼어요', fullBody: '이 모임은 6명까지 함께할 수 있어요.',
    goneTitle: '초대를 찾지 못했어요', goneBody: '링크가 잘렸거나 없어진 모임이에요. 초대한 분께 링크를 다시 받아 주세요.',
    failTitle: '불러오지 못했어요', failBody: '잠시 후 다시 시도해 주세요.', retry: '다시 시도',
    joinTitle: '모임에서 쓸 이름을 알려 주세요', nickname: '닉네임', nicknameHint: '12자까지',
    adult: '만 19세 이상이에요', shown: '내 입맛이 이 모임 사람들에게 보여요.',
    join: '참여하기', needName: '닉네임을 적어 주세요.', needAdult: '만 19세 이상만 참여할 수 있어요.',
    picksTitle: '맛있게 마신 술을 골라 주세요', picksLead: '2병을 고르면 더 잘 맞아요. 3병까지 고를 수 있어요.',
    mindedTitle: '별로였던 술이 있다면 골라 주세요', mindedLead: '없으면 그냥 넘어가도 돼요. 2병까지 고를 수 있어요.',
    likedTab: function (n) { return '맛있게 마신 술' + (n ? ' ' + n : ''); },
    mindedTab: function (n) { return '별로였던 술' + (n ? ' ' + n : ' (선택)'); },
    likedMark: '좋았어요', mindedMark: '별로',
    unsure: '마셔 본 술이 없어요', directionTitle: '어떤 맛이 끌리나요?', directionLead: '하나만 골라 주세요.',
    backToBottles: '술에서 고를게요', seeResult: '결과 보기', saving: '저장하는 중',
    waitingTitle: '한 명만 더 입맛을 넣으면 결과가 나와요', waitingBody: '친구에게 링크를 보내 주세요.',
    choosing: '고르는 중', me: '나',
    all: '전체',
    budgets: {
      under_30k: '3만 원 미만', '30k_50k': '3~5만 원', under_50k: '5만 원 미만', '50k_100k': '5~10만 원',
      over_50k: '5만 원 이상', '100k_200k': '10~20만 원', over_100k: '10만 원 이상', over_200k: '20만 원 이상'
    },
    styles: { red_wine: '레드', white_wine: '화이트', sparkling_wine: '스파클링' },
    ranksTitle: '입맛을 합쳐 새로 찾은 술', ranksSub: '방금 고른 술 빼고, 모두가 만족할 후보예요', place: function (n) { return n + '등'; },
    noRanks: '이 조건에 맞는 술을 찾지 못했어요. 다른 칩을 눌러 보세요.',
    won: function (n) { return n.toLocaleString('ko-KR') + '원'; },
    locked: function (from, to) { return (from === to ? from + '등' : from + '~' + to + '등') + ' 후보가 더 있어요'; },
    lockedCta: function (n) { return '앱에서 나머지 ' + n + '병 보기'; },
    peek: function (place, band, style) { return '힌트: ' + [place + '등', [band, style].filter(Boolean).join(' ')].filter(Boolean).join(' · '); },
    band: function (won) { return Math.floor(won / 10000) + '만 원대'; },
    crown: '내가 사면 1등이 바뀔까?', crownTitle: '오늘은 내가 산다면?',
    crownBody: '술 사는 사람 취향을 3배로 쳐서 1등을 다시 뽑을 수 있어요.', crownCta: '앱에서 내 입맛 1등 만들기',
    chemistry: '우리의 술궁합', oursTitle: '우리가 고른 술', oursSub: '이 취향을 바탕으로 위 순위를 찾았어요',
    // 구간 문장. 경계(80%, 50%)는 주종 공통이고, 사케의 맨 아래 구간은 드물게만 나온다.
    chemistrySteps: {
      whisky: { close: '뭘 골라도 다 같이 맛있게 마실 사이예요', middling: '조금씩 다르지만 딱 맞는 접점이 있어요', apart: '취향이 꽤 갈려요. 아무거나 사면 실패할 확률이 높아요' },
      wine: { close: '뭘 골라도 다 같이 맛있게 마실 사이예요', middling: '조금씩 다르지만 딱 맞는 접점이 있어요', apart: '취향이 꽤 갈려요. 아무거나 사면 실패할 확률이 높아요' },
      sake: { close: '입맛이 잘 맞아요. 웬만한 사케는 다 무난해요', middling: '취향이 살짝 달라요. 아래 추천 술로 고르면 안전해요', apart: '취향이 꽤 갈려요. 피할 술부터 꼭 확인하세요' }
    },
    culprit: function (name, n) { return name + '님 취향까지 맞추려니 후보 ' + n + '병이 빠졌어요'; },
    mineTitle: '오늘은 피할 술', mineBy: function (names) { return names + '님이 별로였대요'; },
    adventureTitle: '오늘은 모험', adventureBody: '아직 아무도 안 마셔본 결이에요. 새로 도전할 때만 골라보세요.',
    more: function (n) { return '외 ' + n + '병'; }, showMore: function (n) { return '외 ' + n + '병 더 보기 ▾'; }, showLess: '접기 ▴',
    picture: '결과 그림 저장·공유', pictureHint: '그림을 길게 눌러 저장할 수 있어요.', share: '공유하기', close: '닫기',
    copyLink: '초대 링크 복사', copied: '복사했어요',
    repick: '내 술 다시 고르기', newGathering: '다른 친구와 새 모임 만들기',
    newGatheringBody: '새 모임은 술결 앱에서 만들 수 있어요.',
    pictureTop: '입맛 합쳐 찾은 1등', pictureFoot: '우리 술궁합 맞추기',
    pictureMine: function (name, by, more) {
      var note = [by ? by + '님 제외' : '', more ? '외 ' + more + '병' : ''].filter(Boolean).join(' · ');
      return '피할 술 · ' + name + (note ? ' (' + note + ')' : '');
    },
    pictureAdventure: function (name, more) { return '오늘의 모험 · ' + name + (more ? ' (외 ' + more + '병)' : ''); }
  };

  var APP_STORE_URL = 'https://apps.apple.com/kr/app/id6834264062';
  var PLAY_STORE_URL = 'https://play.google.com/store/apps/details?id=com.fitkle.soolgyul';
  var MAX_LIKED = 3, MAX_MINDED = 2;
  function chemistryLine(kind, step) {
    var lines = TEXT.chemistrySteps[kind] || {};
    return lines[step] || lines.middling || '';
  }

  var app = document.getElementById('app');
  var config = window.SOOLGYUL_SUPABASE;
  var fragment = location.hash.replace(/^#/, '');
  var token = new URLSearchParams(fragment).get('g') || '';
  var kept = 'soolgyul.gathering.' + token;
  var state = { invite: null, seat: null, view: null, budget: undefined, style: undefined };

  // ---- small helpers ----
  function h(tag, props, children) {
    var node = document.createElement(tag);
    Object.keys(props || {}).forEach(function (name) {
      var value = props[name];
      if (name === 'class') node.className = value;
      else if (name === 'text') node.textContent = value;
      else if (name.slice(0, 2) === 'on') node.addEventListener(name.slice(2), value);
      else if (value === true) node.setAttribute(name, '');
      else if (value !== false && value != null) node.setAttribute(name, value);
    });
    (children || []).forEach(function (child) { if (child) node.appendChild(child); });
    return node;
  }
  function show(nodes, centered) {
    app.className = centered ? 'center' : '';
    app.textContent = '';
    nodes.forEach(function (node) { if (node) app.appendChild(node); });
    window.scrollTo(0, 0);
  }
  function wordmark() {
    return h('img', { class: 'wordmark', src: '/assets/wordmark.webp', alt: '술결', width: 623, height: 160 });
  }
  /** A drink's photo address: the catalog gives its path in the project's storage. */
  function photoUrl(drink) {
    var path = drink.photo_url;
    return !path ? null : path.charAt(0) === '/' && config ? config.url + path : path;
  }
  function photo(drink) {
    var src = photoUrl(drink);
    return src ? h('img', { src: src, alt: '' }) : h('div', { class: 'nophoto' });
  }
  function storeUrl() {
    var ua = navigator.userAgent;
    if (/Android/i.test(ua)) {
      // The invitation rides into a fresh install as the Play install referrer.
      return PLAY_STORE_URL + '&referrer=' + encodeURIComponent(fragment);
    }
    return /iPhone|iPad|iPod/i.test(ua) ? APP_STORE_URL : 'https://soolgyul.com/';
  }
  function day(text) {
    if (!text) return '';
    return new Intl.DateTimeFormat('ko-KR', { timeZone: 'Asia/Seoul', month: 'long', day: 'numeric', weekday: 'short' })
      .format(new Date(text + 'T12:00:00+09:00'));
  }
  function remember(seat) {
    state.seat = seat;
    try {
      if (seat) localStorage.setItem(kept, JSON.stringify(seat));
      else localStorage.removeItem(kept);
    } catch (_) { /* a private window keeps the seat for this visit only */ }
  }
  function recalled() {
    try { return JSON.parse(localStorage.getItem(kept) || 'null'); } catch (_) { return null; }
  }

  /** Calls the gathering function; rejects with { status, code }. */
  function call(route, body) {
    if (!config) return Promise.reject({ status: 0, code: 'no_config' });
    var get = body === undefined;
    return fetch(config.url + '/functions/v1/gathering' + route, {
      method: get ? 'GET' : 'POST',
      headers: get
        ? { Authorization: 'Bearer ' + config.key, apikey: config.key }
        : { Authorization: 'Bearer ' + config.key, apikey: config.key, 'Content-Type': 'application/json' },
      body: get ? undefined : JSON.stringify(body)
    }).then(function (response) {
      return response.json().catch(function () { return {}; }).then(function (answer) {
        if (!response.ok) throw { status: response.status, code: answer.error_code || '' };
        return answer;
      });
    }, function () { throw { status: 0, code: 'network' }; });
  }
  function seated(extra) {
    var body = { id: state.seat.id, seat: state.seat.seat };
    Object.keys(extra || {}).forEach(function (name) { body[name] = extra[name]; });
    return body;
  }

  // ---- screens ----
  function message(title, body, action) {
    show([wordmark(), h('h1', { text: title }), h('p', { text: body }), action], true);
  }
  function failed(again) {
    message(TEXT.failTitle, TEXT.failBody, h('button', { class: 'second', text: TEXT.retry, onclick: again }));
  }
  function appButton(label, second) {
    return h('a', { class: 'button' + (second ? ' second' : ''), href: storeUrl(), text: label });
  }

  function start() {
    if (!token) return message(TEXT.goneTitle, TEXT.goneBody);
    var seat = recalled();
    if (seat) { state.seat = seat; return loadView(); }
    loadInvite();
  }

  function loadInvite() {
    call('/invite?token=' + encodeURIComponent(token)).then(function (invite) {
      state.invite = invite;
      showInvite();
    }, function (error) {
      if (error.status === 404) message(TEXT.goneTitle, TEXT.goneBody);
      else failed(loadInvite);
    });
  }

  function showInvite() {
    var invite = state.invite;
    var facts = h('ul', { class: 'invite-facts' }, [
      invite.meet_on ? h('li', {}, [h('b', { text: TEXT.when }), document.createTextNode(day(invite.meet_on))]) : null,
      h('li', {}, [h('b', { text: TEXT.what }), document.createTextNode(TEXT.kinds[invite.kind] || '')])
    ]);
    var card = h('div', { class: 'card' }, [
      h('h1', { text: invite.name }), facts,
      (invite.people || []).length ? h('p', { class: 'already', text: TEXT.alreadyIn(invite.people) }) : null
    ]);
    var head = [wordmark(), h('p', { text: TEXT.invitedBy(invite.host_name) }), card];
    if (!invite.open) {
      return show(head.concat([h('h2', { text: TEXT.closedTitle }), h('p', { text: TEXT.closedBody }), appButton(TEXT.getApp, true)]));
    }
    if (invite.full) {
      return show(head.concat([h('h2', { text: TEXT.fullTitle }), h('p', { text: TEXT.fullBody }), appButton(TEXT.getApp, true)]));
    }
    show(head.concat([
      h('p', { text: TEXT.inviteLead }),
      h('button', { text: TEXT.joinWeb, onclick: showJoin }),
      appButton(TEXT.openApp, true)
    ]));
  }

  function showJoin() {
    var name = h('input', { type: 'text', id: 'nickname', maxlength: 12, autocomplete: 'nickname', placeholder: TEXT.nicknameHint });
    var adult = h('input', { type: 'checkbox' });
    var problem = h('p', { class: 'problem' });
    var go = h('button', { text: TEXT.join });
    var clear = function () { problem.textContent = ''; };
    name.addEventListener('input', clear);
    adult.addEventListener('change', clear);
    go.addEventListener('click', function () {
      var typed = name.value.trim();
      if (!typed) { problem.textContent = TEXT.needName; return; }
      if (!adult.checked) { problem.textContent = TEXT.needAdult; return; }
      go.disabled = true;
      problem.textContent = '';
      call('/join', { token: token, guest: { name: typed, adult: true } }).then(function (answer) {
        if (answer.status === 'joined' && answer.seat) {
          remember({ id: answer.gathering_id, seat: answer.seat });
          return loadView();
        }
        // Closed or full since the invitation was drawn: show it again as it is now.
        loadInvite();
      }, function (error) {
        go.disabled = false;
        problem.textContent = error.code === 'gathering_guest_name_invalid' ? TEXT.needName
          : error.code === 'adult_confirmation_required' ? TEXT.needAdult : TEXT.failBody;
      });
    });
    show([
      wordmark(), h('h1', { text: TEXT.joinTitle }),
      h('label', { class: 'field', for: 'nickname', text: TEXT.nickname }), name,
      h('label', { class: 'check' }, [adult, h('span', { text: TEXT.adult })]),
      h('p', { class: 'notice', text: TEXT.shown }), problem, go
    ]);
    name.focus();
  }

  function loadView(after) {
    var asked = {};
    if (state.budget !== undefined) asked.budget = state.budget;
    if (state.style !== undefined) asked.style = state.style;
    call('/view', seated(asked)).then(function (view) {
      state.view = view;
      state.budget = view.budget.chosen;
      state.style = view.style.chosen;
      var picks = view.my_picks;
      var picked = picks.liked.length || picks.minded.length || picks.direction;
      if (after) after();
      else if (picked) showResult();
      else showPicks();
    }, function (error) {
      // The seat is gone (taken out, or deleted after the gathering closed):
      // back to the invitation, which says whether it is still open.
      if (error.status === 404 || error.status === 401) { remember(null); loadInvite(); }
      else failed(function () { loadView(after); });
    });
  }

  function showPicks() {
    var view = state.view;
    var liked = view.my_picks.liked.slice(), minded = view.my_picks.minded.slice();
    var direction = view.my_picks.direction;
    var mode = 'liked', byDirection = !!direction && !liked.length && !minded.length;
    var problem = h('p', { class: 'problem' });
    var go = h('button', { text: TEXT.seeResult });

    function draw() {
      var body;
      if (byDirection) {
        body = [
          h('h1', { text: TEXT.directionTitle }), h('p', { text: TEXT.directionLead }),
          h('div', { class: 'directions' }, view.directions.map(function (item) {
            return h('button', {
              'aria-pressed': String(direction === item.key),
              onclick: function () { direction = item.key; draw(); }
            }, [h('b', { text: item.label }), item.hint ? h('span', { text: item.hint }) : null]);
          })),
          h('button', { class: 'text', text: TEXT.backToBottles, onclick: function () { byDirection = false; draw(); } })
        ];
        go.disabled = !direction;
      } else {
        var tab = function (key, label) {
          return h('button', { text: label, 'aria-pressed': String(mode === key), onclick: function () { mode = key; draw(); } });
        };
        body = [
          h('h1', { text: mode === 'liked' ? TEXT.picksTitle : TEXT.mindedTitle }),
          h('p', { text: mode === 'liked' ? TEXT.picksLead : TEXT.mindedLead }),
          view.directions.length
            ? h('button', { class: 'second unsure', text: TEXT.unsure, onclick: function () { byDirection = true; draw(); } })
            : null,
          h('div', { class: 'tabs' }, [tab('liked', TEXT.likedTab(liked.length)), tab('minded', TEXT.mindedTab(minded.length))]),
          h('div', { class: 'bottles' }, view.lineup.map(function (drink) {
            var mark = liked.indexOf(drink.id) >= 0 ? 'liked' : minded.indexOf(drink.id) >= 0 ? 'minded' : '';
            return h('button', { class: 'bottle', 'data-state': mark, onclick: function () { toggle(drink.id); } }, [
              mark ? h('span', { class: 'mark', text: mark === 'liked' ? TEXT.likedMark : TEXT.mindedMark }) : null,
              photo(drink), h('span', { class: 'name', text: drink.name })
            ]);
          }))
        ];
        go.disabled = !liked.length && !minded.length;
      }
      show([wordmark()].concat(body, [h('div', { class: 'stick' }, [problem, go])]));
    }
    function toggle(id) {
      var mine = mode === 'liked' ? liked : minded, other = mode === 'liked' ? minded : liked;
      var at = mine.indexOf(id), there = other.indexOf(id);
      if (at >= 0) mine.splice(at, 1);
      else {
        if (mine.length >= (mode === 'liked' ? MAX_LIKED : MAX_MINDED)) return;
        if (there >= 0) other.splice(there, 1);
        mine.push(id);
      }
      var y = window.scrollY;
      draw();
      window.scrollTo(0, y);
    }
    go.addEventListener('click', function () {
      go.disabled = true;
      go.textContent = TEXT.saving;
      var picks = byDirection ? { liked: [], minded: [], direction: direction } : { liked: liked, minded: minded, direction: null };
      call('/picks', seated(picks)).then(function () {
        loadView(showResult);
      }, function () {
        go.disabled = false;
        go.textContent = TEXT.seeResult;
        problem.textContent = TEXT.failBody;
      });
    });
    draw();
  }

  function shareLine(view) {
    var host = view.people.filter(function (person) { return person.is_host; })[0];
    return TEXT.shareText(host && host.name, day(view.meet_on));
  }

  function installSheet(title, body, cta) {
    var sheet = h('div', { class: 'sheet' });
    var close = function () { sheet.remove(); };
    sheet.appendChild(h('div', {}, [
      h('h1', { text: title }), h('p', { text: body }),
      appButton(cta || TEXT.getApp), h('button', { class: 'text', text: TEXT.close, onclick: close })
    ]));
    sheet.addEventListener('click', function (event) { if (event.target === sheet) close(); });
    document.body.appendChild(sheet);
  }

  function showResult() {
    var view = state.view, result = view.result;
    var nameOf = {};
    view.people.forEach(function (person) { nameOf[person.id] = person.name || ''; });
    var people = h('div', { class: 'people' }, view.people.map(function (person) {
      var label = (person.name || '') + (person.is_me ? ' (' + TEXT.me + ')' : '') + (person.has_taste ? '' : ' · ' + TEXT.choosing);
      return h('span', { class: (person.is_me ? 'me' : '') + (person.has_taste ? '' : ' waiting'), text: label });
    }));
    var again = function () { loadView(showResult); };
    var nodes = [
      wordmark(), h('h1', { text: view.name }),
      h('p', { class: 'faint', text: [day(view.meet_on), TEXT.kinds[view.kind]].filter(Boolean).join(' · ') }), people,
      view.open ? h('button', { class: 'text small', text: TEXT.repick, onclick: showPicks }) : null
    ];

    function chipRow(chips, labels, chosen, pick) {
      if (!chips.chips.length) return null;
      var button = function (key, label) {
        return h('button', { text: label, 'aria-pressed': String(chosen === key), onclick: function () { pick(key); } });
      };
      return h('div', { class: 'chips' }, [button(null, TEXT.all)].concat(chips.chips.map(function (key) {
        return button(key, labels[key] || key);
      })));
    }
    function others(bottle) {
      if (!bottle.more) return null;
      if (!bottle.others || !bottle.others.length) return h('p', { class: 'meta', text: TEXT.more(bottle.more) });
      var summary = h('summary', { text: TEXT.showMore(bottle.more) });
      var details = h('details', {}, [
        summary,
        h('ul', { class: 'small-list' }, bottle.others.map(function (drink) { return h('li', { text: drink.name }); }))
      ]);
      details.addEventListener('toggle', function () {
        summary.textContent = details.open ? TEXT.showLess : TEXT.showMore(bottle.more);
      });
      return details;
    }

    if (!result) {
      nodes.push(h('div', { class: 'card' }, [h('h2', { text: TEXT.waitingTitle, style: 'margin-top:0' }), h('p', { text: TEXT.waitingBody })]));
    } else {
      if (result.chemistry) {
        var culprit = result.culprit && nameOf[result.culprit.person];
        nodes.push(h('div', { class: 'card' }, [
          h('h2', { text: TEXT.chemistry, style: 'margin-top:0' }),
          h('p', { class: 'percent', text: result.chemistry.percent + '%' }),
          h('p', { text: chemistryLine(view.kind, result.chemistry.step), style: 'margin:6px 0 0' }),
          culprit ? h('p', { class: 'faint', text: TEXT.culprit(culprit, result.culprit.bottles), style: 'margin:8px 0 0' }) : null
        ]));
      }
      nodes.push(
        h('button', { class: 'second crown', text: '👑 ' + TEXT.crown, onclick: function () { installSheet(TEXT.crownTitle, TEXT.crownBody, TEXT.crownCta); } }),
        h('h2', { text: TEXT.ranksTitle }), h('p', { class: 'faint sub', text: TEXT.ranksSub }),
        chipRow(view.style, TEXT.styles, state.style, function (key) { state.style = key; again(); }),
        chipRow(view.budget, TEXT.budgets, state.budget, function (key) { state.budget = key; again(); })
      );
      if (!result.ranks.length) nodes.push(h('p', { text: TEXT.noRanks }));
      result.ranks.forEach(function (rank, at) {
        var meta = [rank.drink.style_label || rank.drink.category, rank.price_won ? TEXT.won(rank.price_won) : null]
          .filter(Boolean).join(' · ');
        nodes.push(h('div', { class: 'card' }, [
          h('div', { class: 'rank' + (at === 0 ? ' first' : '') }, [photo(rank.drink), h('div', {}, [
            h('p', { class: 'place', text: TEXT.place(at + 1) }), h('p', { class: 'name', text: rank.drink.name }),
            h('p', { class: 'meta', text: meta })
          ])])
        ]));
      });
      if (result.locked_ranks) {
        var peek = result.locked_peek, place = result.ranks.length + 1;
        nodes.push(h('div', { class: 'card locked' }, [
          peek ? h('div', { class: 'rank peek' }, [
            peek.photo_url ? h('img', { src: photoUrl(peek), alt: '' }) : h('div', { class: 'nophoto' }),
            h('div', {}, [
              h('p', { class: 'place', text: TEXT.peek(place, peek.price_floor_won ? TEXT.band(peek.price_floor_won) : '', peek.style_label) }),
              h('p', { class: 'name hidden-name', text: '●●●●● ●●●' })
            ])
          ]) : null,
          h('p', { text: TEXT.locked(place, place + result.locked_ranks - 1), style: 'margin:12px 0 0' }),
          appButton(TEXT.lockedCta(result.locked_ranks), true)
        ]));
      }
      var apart = result.mine || result.adventure;
      if (apart) {
        var by = result.mine && (result.mine.by || []).map(function (id) { return nameOf[id]; }).filter(Boolean).join(', ');
        nodes.push(h('div', { class: 'card' }, [
          h('h2', { text: result.mine ? TEXT.mineTitle : TEXT.adventureTitle, style: 'margin-top:0' }),
          h('div', { class: 'rank' }, [photo(apart.drink), h('div', {}, [
            h('p', { class: 'name', text: apart.drink.name }),
            h('p', { class: 'meta', text: result.mine ? (by ? TEXT.mineBy(by) : '') : TEXT.adventureBody })
          ])]),
          others(apart)
        ]));
      }
      if (result.ours.length) {
        nodes.push(h('h2', { text: TEXT.oursTitle }), h('p', { class: 'faint sub', text: TEXT.oursSub }), h('ul', { class: 'small-list' }, result.ours.map(function (drink) {
          return h('li', { text: drink.name });
        })));
      }
    }
    var copy = h('button', { class: 'second', text: TEXT.copyLink });
    copy.addEventListener('click', function () {
      var done = function () { copy.textContent = TEXT.copied; setTimeout(function () { copy.textContent = TEXT.copyLink; }, 1800); };
      if (navigator.clipboard) navigator.clipboard.writeText(shareLine(view) + '\n' + location.href).then(done, function () {});
    });
    var canDraw = result && result.ranks.length;
    nodes.push(
      h('button', { class: 'text', text: TEXT.newGathering, onclick: function () { installSheet(TEXT.newGathering, TEXT.newGatheringBody); } }),
      h('div', { class: 'stick bar' }, [
        canDraw ? h('button', { text: TEXT.picture, onclick: function () { showPicture(view); } }) : null,
        copy
      ])
    );
    show(nodes);
  }

  // ---- the 4:5 picture ----
  function loadImage(src) {
    return new Promise(function (resolve) {
      if (!src) return resolve(null);
      var image = new Image();
      image.crossOrigin = 'anonymous';
      image.onload = function () { resolve(image); };
      image.onerror = function () { resolve(null); };
      image.src = src;
    });
  }
  function fitText(context, text, width) {
    if (context.measureText(text).width <= width) return text;
    while (text.length > 1 && context.measureText(text + '…').width > width) text = text.slice(0, -1);
    return text + '…';
  }
  function drawPicture(view) {
    var result = view.result, first = result.ranks[0], W = 1080, H = 1350;
    var nameOf = {};
    view.people.forEach(function (person) { nameOf[person.id] = person.name || ''; });
    return Promise.all([loadImage(photoUrl(first.drink)), loadImage('/assets/wordmark.webp')]).then(function (images) {
      var canvas = document.createElement('canvas');
      canvas.width = W; canvas.height = H;
      var c = canvas.getContext('2d');
      var font = function (size, weight) { c.font = (weight || 400) + ' ' + size + 'px -apple-system, "Apple SD Gothic Neo", "Noto Sans KR", sans-serif'; };
      var round = function (x, y, w, h, r) {
        c.beginPath();
        c.moveTo(x + r, y); c.arcTo(x + w, y, x + w, y + h, r); c.arcTo(x + w, y + h, x, y + h, r);
        c.arcTo(x, y + h, x, y, r); c.arcTo(x, y, x + w, y, r); c.closePath();
      };
      c.fillStyle = '#fbf8f4'; c.fillRect(0, 0, W, H);
      c.textAlign = 'center';
      c.fillStyle = '#5c514c'; font(36, 500);
      c.fillText(fitText(c, view.name, W - 160), W / 2, 96);
      var line = 130;
      if (result.chemistry) {
        round(90, line, W - 180, 200, 36);
        c.fillStyle = '#f4e6e3'; c.fill();
        c.fillStyle = '#66161d'; font(68, 800);
        c.fillText(TEXT.chemistry + ' ' + result.chemistry.percent + '%', W / 2, line + 92);
        c.fillStyle = '#5c514c'; font(34, 500);
        c.fillText(fitText(c, chemistryLine(view.kind, result.chemistry.step), W - 240), W / 2, line + 152);
        line += 200;
      }
      c.fillStyle = '#66161d'; font(40, 800);
      c.fillText(TEXT.pictureTop, W / 2, line + 78);
      // The bottle on a white card with a soft edge, so the photo's own
      // background does not show as a box.
      var top = line + 100, box = 400, side = 380;
      round((W - side) / 2, top, side, box, 40);
      c.fillStyle = '#ffffff'; c.fill();
      c.strokeStyle = '#e6ded6'; c.lineWidth = 2; c.stroke();
      if (images[0]) {
        var scale = Math.min((side - 60) / images[0].width, (box - 60) / images[0].height);
        var w = images[0].width * scale, hh = images[0].height * scale;
        c.drawImage(images[0], (W - w) / 2, top + (box - hh) / 2, w, hh);
      }
      c.fillStyle = '#2b2320'; font(50, 800);
      c.fillText(fitText(c, first.drink.name, W - 140), W / 2, top + box + 72);
      var meta = [first.drink.style_label || '', first.price_won ? TEXT.won(first.price_won) : ''].filter(Boolean).join(' · ');
      c.fillStyle = '#8d827c'; font(30, 500);
      c.fillText(meta, W / 2, top + box + 118);
      line = top + box + 126;
      var apart = result.mine || result.adventure;
      if (apart) {
        var by = result.mine && (result.mine.by || []).map(function (id) { return nameOf[id]; }).filter(Boolean).join(', ');
        var label = result.mine ? TEXT.pictureMine(apart.drink.name, by, apart.more) : TEXT.pictureAdventure(apart.drink.name, apart.more);
        round(90, line + 22, W - 180, 76, 38);
        c.fillStyle = '#efe9e2'; c.fill();
        c.fillStyle = '#2b2320'; font(32, 700);
        c.fillText(fitText(c, label, W - 240), W / 2, line + 72);
        line += 100;
      }
      var names = view.people.filter(function (p) { return p.has_taste && p.name; }).map(function (p) { return p.name; }).join(' · ');
      c.fillStyle = '#8d827c'; font(32, 500);
      c.fillText(fitText(c, names, W - 160), W / 2, line + 56);
      // The foot: the wordmark and the line beside it, centred together.
      c.fillStyle = '#8d827c'; font(28, 500);
      var foot = ' · ' + TEXT.pictureFoot, footWidth = c.measureText(foot).width;
      var mw = images[1] ? 150 : 0, mh = images[1] ? mw * images[1].height / images[1].width : 0;
      var left = (W - mw - footWidth) / 2;
      if (images[1]) c.drawImage(images[1], left, H - 70 - mh * 0.72, mw, mh);
      c.textAlign = 'left';
      c.fillText(foot, left + mw, H - 62);
      c.textAlign = 'center';
      return new Promise(function (resolve, reject) {
        // A photo served without cross-origin leave taints the canvas.
        try { canvas.toBlob(function (blob) { blob ? resolve(blob) : reject(new Error('blob')); }, 'image/png'); }
        catch (error) { reject(error); }
      });
    });
  }
  function showPicture(view) {
    drawPicture(view).then(function (blob) {
      var file = new File([blob], 'soolgyul.png', { type: 'image/png' });
      var address = URL.createObjectURL(blob);
      var sheet = h('div', { class: 'sheet' });
      var close = function () { sheet.remove(); URL.revokeObjectURL(address); };
      var canShare = navigator.canShare && navigator.canShare({ files: [file] });
      sheet.appendChild(h('div', {}, [
        h('img', { class: 'picture', src: address, alt: '' }),
        h('p', { class: 'faint', text: TEXT.pictureHint }),
        canShare ? h('button', {
          text: TEXT.share,
          onclick: function () { navigator.share({ files: [file], text: shareLine(view), url: location.href }).catch(function () {}); }
        }) : null,
        h('button', { class: 'text', text: TEXT.close, onclick: close })
      ]));
      sheet.addEventListener('click', function (event) { if (event.target === sheet) close(); });
      document.body.appendChild(sheet);
    }, function () {});
  }

  // Someone may have joined while this was in the background.
  document.addEventListener('visibilitychange', function () {
    if (!document.hidden && state.view && app.querySelector('.people') && !document.querySelector('.sheet')) {
      loadView(showResult);
    }
  });

  start();
})();
