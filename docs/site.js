(() => {
  'use strict';

  const root = document.documentElement;
  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
  const header = document.querySelector('header');
  const nav = document.getElementById('nav');
  const menuBtn = document.getElementById('menu');
  const themeBtn = document.getElementById('theme');
  const themeMeta = document.querySelector('meta[name="theme-color"]');
  const toastEl = document.querySelector('.toast');

  // 1. Theme toggle
  const syncThemeUI = () => {
    const isLight = root.dataset.theme === 'light';
    if (themeBtn) {
      themeBtn.setAttribute('aria-label', isLight ? '切换到深色主题' : '切换到浅色主题');
    }
    if (themeMeta) {
      themeMeta.setAttribute('content', isLight ? '#f5f9fe' : '#061321');
    }
  };
  syncThemeUI();

  if (themeBtn) {
    themeBtn.addEventListener('click', () => {
      const next = root.dataset.theme === 'light' ? 'dark' : 'light';
      root.dataset.theme = next;
      try {
        localStorage.setItem('snowcastle-theme', next);
      } catch {}
      syncThemeUI();
    });
  }

  // 2. Header pinning & mobile drawer
  const setMenuOpen = (open) => {
    if (!header || !menuBtn) return;
    header.classList.toggle('open', open);
    menuBtn.setAttribute('aria-expanded', String(open));
    menuBtn.setAttribute('aria-label', open ? '关闭导航菜单' : '导航菜单');
    if (open) nav?.querySelector('a')?.focus({ preventScroll: true });
  };

  const syncHeaderPinned = () => {
    if (!header) return;
    header.classList.toggle('pinned', window.scrollY > 12);
  };
  syncHeaderPinned();

  if (menuBtn) {
    menuBtn.addEventListener('click', () => {
      setMenuOpen(!header.classList.contains('open'));
    });
  }

  if (nav) {
    nav.addEventListener('click', (e) => {
      if (e.target.closest('a')) setMenuOpen(false);
    });
  }

  document.addEventListener('click', (e) => {
    if (header && header.classList.contains('open') && !header.contains(e.target)) {
      setMenuOpen(false);
    }
  });

  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && header && header.classList.contains('open')) {
      setMenuOpen(false);
      if (menuBtn) menuBtn.focus();
    }
  });

  window.addEventListener('resize', () => {
    if (window.innerWidth > 960 && header && header.classList.contains('open')) {
      setMenuOpen(false);
    }
  });

  // 3. Active navigation link tracking
  const navLinks = nav ? Array.from(nav.querySelectorAll('a[href^="#"]')) : [];
  const navSections = navLinks
    .map((link) => {
      const id = link.getAttribute('href').slice(1);
      const el = id ? document.getElementById(id) : null;
      return el ? { link, id, el } : null;
    })
    .filter(Boolean);

  const syncActiveNav = () => {
    if (!navSections.length) return;
    const headerHeight = header ? header.offsetHeight : 78;
    const offset = headerHeight + 80;
    let active = navSections[0];

    if (window.scrollY > 60) {
      for (const item of navSections) {
        if (item.id === 'top') continue;
        if (item.el.getBoundingClientRect().top <= offset) {
          active = item;
        }
      }
      const nearBottom =
        window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 40;
      if (nearBottom) {
        active = navSections[navSections.length - 1];
      }
    }

    for (const item of navSections) {
      if (item === active) {
        item.link.setAttribute('aria-current', 'location');
      } else {
        item.link.removeAttribute('aria-current');
      }
    }
  };
  syncActiveNav();

  let scrollTicking = false;
  window.addEventListener(
    'scroll',
    () => {
      if (scrollTicking) return;
      scrollTicking = true;
      window.requestAnimationFrame(() => {
        syncHeaderPinned();
        syncActiveNav();
        scrollTicking = false;
      });
    },
    { passive: true }
  );

  // 4. Clipboard copy & Toast
  let toastTimer = null;
  const showToast = (message) => {
    if (!toastEl) return;
    if (toastTimer) clearTimeout(toastTimer);
    toastEl.textContent = message;
    toastTimer = setTimeout(() => {
      toastEl.textContent = '';
      toastTimer = null;
    }, 2400);
  };

  const copyText = async (text) => {
    if (navigator.clipboard && window.isSecureContext) {
      try {
        await navigator.clipboard.writeText(text);
        return true;
      } catch {}
    }
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.setAttribute('readonly', '');
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    ta.style.left = '-9999px';
    document.body.appendChild(ta);
    ta.select();
    let ok = false;
    try {
      ok = document.execCommand('copy');
    } catch {}
    document.body.removeChild(ta);
    return ok;
  };

  document.querySelectorAll('button[data-hash]').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const hash = btn.dataset.hash;
      if (!hash) return;
      const ok = await copyText(hash);
      if (ok) showToast('已复制 SHA-256 校验值');
      else window.prompt('请手动复制 SHA-256 校验值', hash);
    });
  });

  document.querySelectorAll('button[data-copy]').forEach((btn) => {
    const defaultLabel = btn.textContent;
    let resetTimer = null;
    btn.addEventListener('click', async () => {
      const target = document.getElementById(btn.dataset.copy);
      if (!target) return;
      const ok = await copyText(target.textContent.trim());
      if (ok) {
        if (resetTimer) clearTimeout(resetTimer);
        btn.textContent = '已复制';
        resetTimer = setTimeout(() => {
          btn.textContent = defaultLabel;
          resetTimer = null;
        }, 1800);
      }
      showToast(ok ? '已复制命令' : '复制失败，请手动复制');
    });
  });

  // 5. Horizontal scroll rails (gallery & projects)
  const attachRail = (sectionSelector, railSelector) => {
    const section = document.querySelector(sectionSelector);
    if (!section) return () => {};
    const rail = section.querySelector(railSelector);
    const bar = section.querySelector('.rail-progress span');
    const controls = section.querySelector('.rail-controls');
    const prevBtn = section.querySelector('.rail-controls .previous');
    const nextBtn = section.querySelector('.rail-controls .next');
    if (!rail) return () => {};

    const update = () => {
      const maxScroll = Math.max(0, rail.scrollWidth - rail.clientWidth);
      if (controls) controls.hidden = maxScroll <= 2;
      if (bar && maxScroll > 2) {
        const minBar = Math.max(15, (rail.clientWidth / rail.scrollWidth) * 100);
        const pct = (rail.scrollLeft / maxScroll) * (100 - minBar) + minBar;
        bar.style.width = `${Math.min(100, Math.max(minBar, pct)).toFixed(2)}%`;
      }
      if (prevBtn) prevBtn.disabled = maxScroll <= 2 || rail.scrollLeft <= 2;
      if (nextBtn) nextBtn.disabled = maxScroll <= 2 || rail.scrollLeft >= maxScroll - 2;
    };

    const scrollStep = (dir) => {
      const step = Math.max(240, Math.round(rail.clientWidth * 0.78));
      rail.scrollBy({ left: dir * step, behavior: reducedMotion.matches ? 'instant' : 'smooth' });
    };

    if (prevBtn) prevBtn.addEventListener('click', () => scrollStep(-1));
    if (nextBtn) nextBtn.addEventListener('click', () => scrollStep(1));
    rail.addEventListener('scroll', update, { passive: true });
    window.addEventListener('resize', update);
    update();
    return update;
  };

  const updateGalleryRail = attachRail('#gallery', '.gallery-rail');
  const updateProjectsRail = attachRail('#ecosystem', '.projects');

  // 6. Gallery filter
  const allShots = Array.from(document.querySelectorAll('.gallery-rail .shot'));
  const galleryRail = document.querySelector('.gallery-rail');
  const filterBtns = Array.from(document.querySelectorAll('#gallery .filters button[data-filter]'));

  filterBtns.forEach((btn) => {
    btn.addEventListener('click', () => {
      const filter = btn.dataset.filter || 'all';
      filterBtns.forEach((b) => b.setAttribute('aria-pressed', String(b === btn)));
      allShots.forEach((shot) => {
        shot.hidden = filter !== 'all' && shot.dataset.cat !== filter;
      });
      if (galleryRail) galleryRail.scrollLeft = 0;
      window.requestAnimationFrame(updateGalleryRail);
    });
  });

  // Swipe through previews without capturing vertical page scroll or pinch zoom.
  const onSwipe = (element, step) => {
    let start;
    element.addEventListener('touchstart', (event) => {
      start = event.touches.length === 1 ? event.touches[0] : null;
    }, { passive: true });
    element.addEventListener('touchcancel', () => { start = null; });
    element.addEventListener('touchend', (event) => {
      if (!start) return;
      const end = event.changedTouches[0];
      const dx = end.clientX - start.clientX;
      const dy = end.clientY - start.clientY;
      start = null;
      if (Math.abs(dx) > 40 && Math.abs(dx) > Math.abs(dy) * 1.5) {
        if (event.cancelable) event.preventDefault();
        step(dx < 0 ? 1 : -1);
      }
    }, { passive: false });
  };

  // 7. Full-size screenshot lightbox
  const viewer = document.getElementById('viewer');
  const viewerImg = viewer ? viewer.querySelector('img') : null;
  const viewerCaption = viewer ? viewer.querySelector('.viewer-bar span') : null;
  const viewerClose = viewer ? viewer.querySelector('.close') : null;
  const viewerPrev = viewer ? viewer.querySelector('.viewer-bar .previous') : null;
  const viewerNext = viewer ? viewer.querySelector('.viewer-bar .next') : null;

  let viewerItems = [];
  let viewerIndex = 0;

  const shotToItem = (el) => {
    const img = el.querySelector('img');
    const span = el.querySelector('span');
    return {
      el,
      src: img ? img.getAttribute('src') : '',
      alt: img ? img.alt : '',
      label: span ? span.textContent.trim() : img ? img.alt : '',
    };
  };

  const renderViewer = () => {
    if (!viewer || !viewerImg || !viewerItems.length) return;
    const item = viewerItems[viewerIndex];
    viewerImg.src = item.src;
    viewerImg.alt = item.alt;
    if (viewerCaption) {
      viewerCaption.textContent = `${item.label} · ${viewerIndex + 1} / ${viewerItems.length}`;
    }
    const single = viewerItems.length <= 1;
    if (viewerPrev) viewerPrev.disabled = single;
    if (viewerNext) viewerNext.disabled = single;
  };

  const openViewer = (items, startIndex) => {
    if (!viewer || !items.length) return;
    viewerItems = items;
    viewerIndex = ((startIndex % items.length) + items.length) % items.length;
    renderViewer();
    if (typeof viewer.showModal === 'function' && !viewer.open) {
      viewer.showModal();
      schedule();
    }
  };

  const stepViewer = (dir) => {
    if (viewerItems.length <= 1) return;
    viewerIndex = (viewerIndex + dir + viewerItems.length) % viewerItems.length;
    renderViewer();
  };

  if (viewer) {
    if (viewerImg) onSwipe(viewerImg, stepViewer);
    if (viewerClose) {
      viewerClose.addEventListener('click', () => viewer.close());
    }
    if (viewerPrev) {
      viewerPrev.addEventListener('click', () => stepViewer(-1));
    }
    if (viewerNext) {
      viewerNext.addEventListener('click', () => stepViewer(1));
    }
    viewer.addEventListener('click', (e) => {
      if (e.target === viewer) viewer.close();
    });
    document.addEventListener('keydown', (e) => {
      if (!viewer.open) return;
      if (e.key === 'ArrowLeft') {
        e.preventDefault();
        stepViewer(-1);
      } else if (e.key === 'ArrowRight') {
        e.preventDefault();
        stepViewer(1);
      }
    });
  }

  allShots.forEach((shot) => {
    shot.addEventListener('click', () => {
      const visible = allShots.filter((s) => !s.hidden);
      const items = visible.map(shotToItem);
      const idx = visible.indexOf(shot);
      openViewer(items, idx >= 0 ? idx : 0);
    });
  });

  // System carousel. Stop rotating when the visitor takes control.
  const hero = document.querySelector('.hero');
  const screen = hero.querySelector('#screen');
  const phone = hero.querySelector('.phone');
  const tabs = Array.from(hero.querySelectorAll('[data-shot]'));
  const stories = hero.querySelectorAll('.intro');
  const playback = hero.querySelector('.playback');
  const facts = document.querySelector('.facts dl');
  const androidFacts = Array.from(facts.querySelectorAll('dd'), item => item.textContent);
  const harmonyFacts = ['N71 · N66m', '7.0.0.39 (26)', '16 KiB 内存页', '双机实测'];
  let slide = 0;
  let timer;
  const interval = 4500;
  hero.style.setProperty('--interval', interval + 'ms');
  let playing = true;
  let inView = true;

  const showSlide = (index) => {
    slide = (index + tabs.length) % tabs.length;
    const oh = slide === 1;
    hero.classList.toggle('is-oh', oh);
    tabs.forEach((tab, i) => {
      tab.setAttribute('aria-pressed', String(i === slide));
      stories[i].inert = i !== slide;
    });
    const active = shotToItem(document.getElementById(tabs[slide].dataset.shot));
    screen.src = active.src;
    screen.alt = active.alt;
    phone.setAttribute('aria-label', '放大' + active.alt);
    if (!reducedMotion.matches) screen.animate([{opacity: .25}, {opacity: 1}], 360);
    facts.classList.toggle('oh-facts', oh);
    facts.querySelectorAll('dd').forEach((dd, i) => {
      dd.textContent = (oh ? harmonyFacts : androidFacts)[i];
    });
    const labels = facts.querySelectorAll('dt');
    labels[1].lastChild.textContent = oh ? 'OpenHarmony' : 'LineageOS 24';
    labels[3].lastChild.textContent = oh ? '2 GB RAM' : '16 GiB';
  };

  const schedule = () => {
    clearTimeout(timer);
    const running = playing && inView && !document.hidden && !viewer.open;
    hero.classList.toggle('rotating', running);
    if (running) {
      timer = setTimeout(() => {
        showSlide(slide + 1);
        schedule();
      }, interval);
    }
    playback.setAttribute('aria-label', playing ? '暂停轮播' : '播放轮播');
    playback.querySelector('path').setAttribute('d', playing ? 'M8 5v14M16 5v14' : 'M7 4l12 8-12 8Z');
  };
  const pause = () => { playing = false; schedule(); };
  const select = (index) => { showSlide(index); schedule(); };
  playback.addEventListener('click', () => { playing = !playing; schedule(); });
  tabs.forEach((tab, i) => tab.addEventListener('click', () => select(i)));
  hero.querySelector('.stories').addEventListener('focusin', pause);
  hero.addEventListener('keydown', (event) => {
    if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return;
    event.preventDefault();
    select(slide + (event.key === 'ArrowRight' ? 1 : -1));
    tabs[slide].focus({preventScroll:true});
  });
  onSwipe(hero, dir => select(slide + dir));
  document.addEventListener('visibilitychange', schedule);
  viewer.addEventListener('close', schedule);
  if ('IntersectionObserver' in window) {
    new IntersectionObserver(([entry]) => {
      inView = entry.isIntersecting;
      schedule();
    }).observe(hero);
  }
  schedule();

  const pair = document.querySelector('.pair');
  const ohShots = allShots.filter(shot => shot.dataset.cat === 'ohos');
  const ohItems = () => [...ohShots, pair].map(shotToItem);
  const openOh = (index) => openViewer(ohItems(), index);
  pair.addEventListener('click', () => openOh(ohShots.length));
  document.querySelectorAll('.oh-screens [data-preview]').forEach(button => {
    button.addEventListener('click', () => openOh(ohShots.findIndex(shot => shot.id === button.dataset.preview)));
  });
  document.querySelector('#oh-gallery').addEventListener('click', () => openOh(0));
  document.querySelector('#oh-filter').addEventListener('click', () => {
    document.querySelector('[data-filter="ohos"]').click();
  });
  phone.addEventListener('click', () => {
    if (slide === 1) openOh(0);
    else openViewer(allShots.filter(s => s.dataset.cat !== 'ohos').map(shotToItem), 0);
  });


  // 9. Download mode switcher
  const modeBtns = Array.from(document.querySelectorAll('.modes button[data-mode]'));
  const modeInfo = document.getElementById('mode-info');
  const tempInfo = document.getElementById('temporary-info');
  const bootFiles = Array.from(document.querySelectorAll('.file[data-boot]'));

  const setDownloadMode = (mode) => {
    modeBtns.forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.mode === mode)));
    if (modeInfo) modeInfo.hidden = mode !== 'persist';
    if (tempInfo) tempInfo.hidden = mode !== 'temporary';
    bootFiles.forEach((f) => {
      f.hidden = f.dataset.boot !== mode;
    });
  };

  modeBtns.forEach((btn) => {
    btn.addEventListener('click', () => setDownloadMode(btn.dataset.mode));
  });

  // 10. Auto-open targeted <details> on anchor navigation
  const openTargetDetails = (hash) => {
    if (!hash || hash.length < 2) return;
    let id = hash.slice(1);
    try {
      id = decodeURIComponent(id);
    } catch {}
    const target = document.getElementById(id);
    if (target && target.tagName === 'DETAILS') {
      target.open = true;
    }
  };

  openTargetDetails(window.location.hash);
  window.addEventListener('hashchange', () => openTargetDetails(window.location.hash));
  document.addEventListener('click', (e) => {
    const link = e.target.closest('a[href^="#"]');
    if (link) openTargetDetails(link.getAttribute('href'));
  });

  window.addEventListener('load', () => {
    updateGalleryRail();
    updateProjectsRail();
  });
})();
