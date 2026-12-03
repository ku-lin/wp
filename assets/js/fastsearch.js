import * as params from '@params';

const input = document.getElementById('searchInput');
const list = document.getElementById('searchResults');
const status = document.getElementById('search-status');
let fuse;
let timer;

const highlight = (element, text, query) => {
    const value = String(text || '');
    const position = value.toLocaleLowerCase().indexOf(query.toLocaleLowerCase());
    if (position < 0) { element.textContent = value; return; }
    const mark = document.createElement('mark');
    mark.textContent = value.slice(position, position + query.length);
    element.append(value.slice(0, position), mark, value.slice(position + query.length));
};

const snippet = (result) => {
    const match = result.matches?.find(item => item.key === 'content');
    const text = String(match?.value || result.item.summary || result.item.content || '').replace(/\s+/g, ' ').trim();
    const start = Math.max(0, (match?.indices?.[0]?.[0] || 0) - 35);
    return `${start ? '…' : ''}${text.slice(start, start + 150)}${text.length > start + 150 ? '…' : ''}`;
};

const search = () => {
    if (!fuse) return;
    const query = input.value.trim();
    const url = new URL(window.location.href);
    if (query) url.searchParams.set('q', query);
    else url.searchParams.delete('q');
    history.replaceState(null, '', url);
    list.replaceChildren();
    if (!query) {
        status.textContent = `已收录 ${fuse.getIndex().size()} 篇笔记，输入关键词开始搜索。`;
        return;
    }
    const results = fuse.search(query, {limit: params.fuseOpts?.limit || 30});
    const fragment = document.createDocumentFragment();
    for (const result of results) {
        const row = document.createElement('li');
        row.className = 'search-result-item';
        const title = document.createElement('h2');
        title.className = 'search-result-title';
        const link = document.createElement('a');
        link.href = result.item.permalink;
        highlight(link, result.item.title, query);
        title.append(link);
        const path = document.createElement('div');
        path.className = 'search-result-meta';
        path.textContent = result.item.path || '笔记';
        const preview = document.createElement('p');
        preview.className = 'search-result-preview';
        highlight(preview, snippet(result), query);
        row.append(path, title, preview);
        fragment.append(row);
    }
    list.append(fragment);
    status.textContent = results.length
        ? `找到 ${results.length}${results.length === 30 ? '+' : ''} 条相关笔记。`
        : `没有找到“${query}”相关笔记，试试缩短关键词或换一种说法。`;
};

const init = async () => {
    if (!input || !list) return;
    input.value = new URLSearchParams(location.search).get('q')?.slice(0, 64) || '';
    try {
        const response = await fetch('../index.json');
        if (!response.ok) throw new Error(`Search index: ${response.status}`);
        fuse = new Fuse(await response.json(), {
            distance: 120, threshold: 0.34, ignoreLocation: true,
            ...params.fuseOpts, includeMatches: true,
            keys: [{name: 'title', weight: 0.45}, {name: 'path', weight: 0.15},
                {name: 'summary', weight: 0.15}, {name: 'content', weight: 0.25}]
        });
        input.disabled = false;
        search();
        input.focus();
    } catch (error) {
        status.textContent = '搜索索引加载失败，请刷新重试，或从顶部导航进入知识库浏览。';
        console.error(error);
    }
};

input?.addEventListener('input', event => {
    clearTimeout(timer);
    if (!event.isComposing) timer = setTimeout(search, 120);
});
input?.addEventListener('compositionend', search);
input?.addEventListener('search', search);
document.addEventListener('keydown', event => {
    const links = [...list.querySelectorAll('h2 a')];
    const active = document.activeElement;
    if (active !== input && !links.includes(active)) return;
    if (event.key === 'Escape') {
        input.value = '';
        search();
        input.focus();
    } else if (event.key === 'ArrowDown') {
        event.preventDefault();
        links[Math.min(links.indexOf(active) + 1, links.length - 1)]?.focus();
    } else if (event.key === 'ArrowUp') {
        event.preventDefault();
        (links[links.indexOf(active) - 1] || input).focus();
    } else if (event.key === 'Enter' && active === input) {
        clearTimeout(timer);
        search();
        list.querySelector('h2 a')?.click();
    }
});
if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init, {once: true});
else init();
