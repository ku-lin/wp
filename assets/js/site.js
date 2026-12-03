const filter = document.getElementById('directory-filter');
if (filter) {
    const rows = [...document.querySelectorAll('.explorer-entry')];
    const empty = document.querySelector('.directory-empty');
    const status = document.getElementById('directory-status');
    const names = rows.map(row => row.querySelector('.explorer-name').textContent.normalize('NFKC').toLocaleLowerCase());
    filter.addEventListener('input', () => {
        const query = filter.value.trim().normalize('NFKC').toLocaleLowerCase();
        let count = 0;
        rows.forEach((row, index) => {
            row.hidden = !names[index].includes(query);
            if (!row.hidden) count++;
        });
        status.textContent = `${count} 个条目`;
        empty.hidden = count !== 0;
    });
}

const navToggle = document.querySelector('.knowledge-nav-toggle');
navToggle?.addEventListener('click', () => {
    const expanded = navToggle.getAttribute('aria-expanded') !== 'true';
    navToggle.setAttribute('aria-expanded', String(expanded));
    document.getElementById('knowledge-nav-panel').classList.toggle('is-open', expanded);
});

// Keep duplicate TOC links in sync (desktop sidebar and mobile disclosure).
const article = document.querySelector('.post-content');
if (article) {
    const headings = [...article.querySelectorAll('h1[id],h2[id],h3[id],h4[id]')];
    const links = [...document.querySelectorAll('.reading-toc a, .mobile-toc a')];
    let queued = false;
    const update = () => {
        const offset = document.querySelector('.header')?.offsetHeight || 60;
        let current = headings[0]?.id;
        for (const heading of headings) {
            if (heading.getBoundingClientRect().top <= offset + 48) current = heading.id;
        }
        links.forEach(link => {
            if (decodeURIComponent(link.hash.slice(1)) === current) link.setAttribute('aria-current', 'location');
            else link.removeAttribute('aria-current');
        });
        queued = false;
    };
    window.addEventListener('scroll', () => {
        if (!queued) { queued = true; requestAnimationFrame(update); }
    }, {passive: true});
    update();
}
