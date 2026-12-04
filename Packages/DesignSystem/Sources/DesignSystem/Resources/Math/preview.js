"use strict";

const markdown = markdownit({html: false, breaks: true, linkify: false});
const escapeHTML = markdown.utils.escapeHtml;
const delimiters = [
    {open: "$$", close: "$$", display: true},
    {open: "\\[", close: "\\]", display: true},
    {open: "\\(", close: "\\)", display: false},
    {open: "$", close: "$", display: false}
];

function closingDelimiter(source, start, end, pair) {
    for (let index = start; index < end; index++) {
        if (source.startsWith(pair.close, index)) {
            if (pair.open !== "$" || (source[index - 1] !== "$" && source[index + 1] !== "$")) {
                return index;
            }
        }
        if (source[index] === "\\") index++;
    }
    return -1;
}

function renderMath(source, displayMode) {
    try {
        return katex.renderToString(source.trim(), {
            displayMode,
            throwOnError: true,
            trust: false,
            maxSize: 20,
            maxExpand: 500,
            strict: "ignore"
        });
    } catch (error) {
        return '<span class="math-error" title="' + escapeHTML(error.message) + '">' +
            escapeHTML(source) + "</span>";
    }
}

markdown.inline.ruler.before("escape", "study_math", function (state, silent) {
    const pair = delimiters.find(item => state.src.startsWith(item.open, state.pos));
    if (!pair) return false;

    const start = state.pos + pair.open.length;
    const end = closingDelimiter(state.src, start, state.posMax, pair);
    if (end <= start) return false;
    const source = state.src.slice(start, end);
    if (pair.open === "$" && (/^\s|\s$|\n/.test(source) || /[0-9]/.test(state.src[end + 1] || ""))) {
        return false;
    }

    if (!silent) {
        const token = state.push("study_math", "", 0);
        token.content = source;
        token.meta = pair;
    }
    state.pos = end + pair.close.length;
    return true;
});

markdown.block.ruler.before("fence", "study_display_math", function (state, first, last, silent) {
    if (state.sCount[first] - state.blkIndent >= 4) return false;
    const line = index => state.src.slice(state.bMarks[index] + state.tShift[index], state.eMarks[index]);
    const opening = line(first);
    const pair = delimiters.find(item => item.display && opening.startsWith(item.open));
    if (!pair) return false;
    const parts = [opening.slice(pair.open.length)];
    let index = first;
    while (index < last) {
        const text = parts[parts.length - 1];
        const end = closingDelimiter(text, 0, text.length, pair);
        if (end >= 0) {
            if (text.slice(end + pair.close.length).trim()) return false;
            parts[parts.length - 1] = text.slice(0, end);
            if (!silent) {
                const token = state.push("study_math", "", 0);
                token.block = true;
                token.content = parts.join("\n");
                token.meta = pair;
                token.map = [first, index + 1];
            }
            state.line = index + 1;
            return true;
        }
        index++;
        if (index < last) parts.push(line(index));
    }
    return false;
});

markdown.renderer.rules.study_math = (tokens, index) => {
    const token = tokens[index];
    return renderMath(token.content, token.meta.display);
};
const codeFence = markdown.renderer.rules.fence;
markdown.renderer.rules.fence = (tokens, index, options, env, renderer) => {
    return /^(math|latex)\s*$/i.test(tokens[index].info.trim())
        ? renderMath(tokens[index].content, true)
        : codeFence(tokens, index, options, env, renderer);
};
markdown.renderer.rules.image = (tokens, index) => escapeHTML(tokens[index].content);
markdown.renderer.rules.link_open = () => "";
markdown.renderer.rules.link_close = () => "";

function renderMaterialHTML(source) {
    return markdown.render(source);
}

function showMaterial(source) {
    document.getElementById("preview").innerHTML = renderMaterialHTML(source);
}
