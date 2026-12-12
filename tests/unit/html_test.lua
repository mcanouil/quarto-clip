--- Clip - Unit tests of the HTML writer
--- @module "html_test"
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil
--- @brief Tests of `render` in `clip-html.lua`.
--- @description Each case is a function that passes when it does not raise.
--- A case reads the HTML that `render` writes for one shortcode call.

local helpers = require('helpers')
local equal, contains, lacks, raises = helpers.equal, helpers.contains, helpers.lacks, helpers.raises
local fixtures = helpers.fixtures

--- Run `fn` with a stand-in for the `quarto` global, then remove it.
--- @param language table<string, string>|nil The `language` values of the document
--- @param fn fun(writer: table, core: table, stub: table)
local function with_writer(language, fn)
  local stub = helpers.quarto_stub(language)
  quarto = stub
  helpers.forget()
  local ok, err = pcall(function()
    local core = helpers.load('clip-core.lua')
    core.warn = function() end
    fn(helpers.load('clip-html.lua'), core, stub)
  end)
  quarto = nil
  if not ok then
    error(err, 0)
  end
end

--- Write the HTML of one shortcode call, written in a page of the fixtures directory.
--- @param flags string[]|nil Bare flags
--- @param options table<string, string>|nil Options. `src` is `ok.mp4` when it is not set
--- @param meta table|nil Document metadata
--- @param language table<string, string>|nil The `language` values of the document
--- @return string html
--- @return table stub The `quarto` stand-in, with the recorded calls
local function html_of(flags, options, meta, language)
  options = options or {}
  options.src = options.src or 'ok.mp4'
  local html, recorded
  with_writer(language, function(writer, core, stub)
    local clip = core.parse(helpers.args(flags), helpers.kwargs(options), meta or {}, fixtures)
    html = writer.render(clip).text
    recorded = stub
  end)
  return html, recorded
end

--- Read the opening tag of the first element with this name.
--- @param html string
--- @param name string
--- @return string tag
local function tag_of(html, name)
  local tag = html:match('<' .. name .. '[%s>][^>]*>') or html:match('<' .. name .. '>')
  if tag == nil then
    error('no <' .. name .. '> element in "' .. html .. '"', 2)
  end
  return tag
end

--- Test that a tag has a bare or valued attribute with exactly this name.
--- @param tag string
--- @param name string
--- @return boolean
local function has_attribute(tag, name)
  return tag:find('%s' .. name:gsub('%-', '%%-') .. '[%s=>]') ~= nil
end

local cases = {}

cases['render-returns-a-raw-html-block'] = function()
  with_writer(nil, function(writer, core)
    local clip = core.parse(helpers.args(), helpers.kwargs({ src = 'ok.mp4' }), {}, fixtures)
    local block = writer.render(clip)
    equal(block.t, 'RawBlock', 'element')
    equal(block.format, 'html', 'format')
  end)
end

cases['a-figure-holds-the-video'] = function()
  local html = html_of()
  local figure = html:match('<figure.-</figure>')
  if figure == nil then
    error('no <figure> element')
  end
  contains(figure, '<video', 'video in the figure')
  contains(figure, '</video>', 'video end tag in the figure')
end

cases['the-video-always-has-controls-and-playsinline'] = function()
  local video = tag_of(html_of(), 'video')
  equal(has_attribute(video, 'controls'), true, 'controls')
  equal(has_attribute(video, 'playsinline'), true, 'playsinline')
end

cases['the-video-has-the-short-name-as-aria-label'] = function()
  local video = tag_of(html_of(nil, { ['aria-label'] = 'A menu opens.' }), 'video')
  contains(video, 'aria-label="A menu opens."', 'aria-label')
end

cases['the-short-name-is-escaped'] = function()
  local video = tag_of(html_of(nil, { ['aria-label'] = 'The "Save" <button> & more' }), 'video')
  contains(video, 'aria-label="The &quot;Save&quot; &lt;button&gt; &amp; more"', 'escaped aria-label')
end

cases['the-video-has-a-source-with-the-file-and-its-type'] = function()
  local source = tag_of(html_of(), 'source')
  contains(source, 'src="ok.mp4"', 'src')
  contains(source, 'type="video/mp4"', 'type')
end

cases['a-webm-source-has-its-type'] = function()
  pandoc.system.with_temporary_directory('clip-html', function(dir)
    helpers.write(pandoc.path.join({ dir, 'demo.webm' }), 'video')
    with_writer(nil, function(writer, core)
      local clip = core.parse(helpers.args(), helpers.kwargs({ src = 'demo.webm' }), {}, dir)
      contains(tag_of(writer.render(clip).text, 'source'), 'type="video/webm"', 'type')
    end)
  end)
end

cases['the-autoplay-attribute-is-never-written'] = function()
  for _, flags in ipairs({ {}, { 'autoplay' }, { 'autoplay', 'loop' } }) do
    local video = tag_of(html_of(flags), 'video')
    equal(has_attribute(video, 'autoplay'), false, 'autoplay attribute')
  end
end

cases['a-clip-that-asks-for-autoplay-is-marked-for-the-script'] = function()
  equal(has_attribute(tag_of(html_of({ 'autoplay' }), 'video'), 'data-clip-autoplay'), true, 'with autoplay')
  equal(has_attribute(tag_of(html_of({ 'loop' }), 'video'), 'data-clip-autoplay'), false, 'with loop only')
  equal(has_attribute(tag_of(html_of(), 'video'), 'data-clip'), true, 'data-clip')
end

cases['muted-is-written-with-autoplay-or-loop'] = function()
  equal(has_attribute(tag_of(html_of({ 'autoplay' }), 'video'), 'muted'), true, 'autoplay')
  equal(has_attribute(tag_of(html_of({ 'loop' }), 'video'), 'muted'), true, 'loop')
  equal(has_attribute(tag_of(html_of({ 'muted' }), 'video'), 'muted'), true, 'muted')
  equal(has_attribute(tag_of(html_of(), 'video'), 'muted'), false, 'no flag')
end

cases['loop-is-written-only-when-asked-for'] = function()
  equal(has_attribute(tag_of(html_of({ 'loop' }), 'video'), 'loop'), true, 'loop')
  equal(has_attribute(tag_of(html_of({ 'autoplay' }), 'video'), 'loop'), false, 'autoplay only')
end

cases['preload-is-written-as-given'] = function()
  contains(tag_of(html_of(nil, { preload = 'none' }), 'video'), 'preload="none"', 'preload')
  equal(has_attribute(tag_of(html_of(), 'video'), 'preload'), false, 'no preload')
end

cases['start-is-a-media-fragment-of-the-source'] = function()
  contains(tag_of(html_of(nil, { start = '2.5' }), 'source'), 'src="ok.mp4#t=2.5"', 'start')
end

cases['start-is-also-a-data-attribute-for-the-script'] = function()
  contains(tag_of(html_of(nil, { start = '2.5' }), 'video'), 'data-clip-start="2.5"', 'start')
  equal(has_attribute(tag_of(html_of(), 'video'), 'data-clip-start'), false, 'no start')
end

cases['the-clip-file-is-a-resource-even-with-a-start-time'] = function()
  local _, stub = html_of(nil, { start = '2.5' })
  equal(stub.resources[1], pandoc.path.join({ fixtures, 'ok.mp4' }), 'resource')
end

cases['a-start-that-is-not-a-number-is-an-error'] = function()
  raises(function() html_of(nil, { start = 'soon' }) end, { 'start', '"soon"', 'ok.mp4' }, 'start')
end

cases['a-size-in-pixels-is-an-attribute-and-another-size-is-a-style'] = function()
  local video = tag_of(html_of(nil, { width = '320', height = '180' }), 'video')
  contains(video, 'width="320"', 'width')
  contains(video, 'height="180"', 'height')
  video = tag_of(html_of(nil, { width = '50%' }), 'video')
  contains(video, 'style="width: 50%;"', 'width as a style')
  equal(has_attribute(video, 'width'), false, 'no width attribute')
end

cases['each-track-has-kind-srclang-and-label'] = function()
  local html = html_of(nil, {
    captions = 'ok.vtt,ok.fr.vtt', descriptions = 'ok.vtt', chapters = 'ok.vtt',
  })
  local tracks = {}
  for tag in html:gmatch('<track[^>]*>') do
    tracks[#tracks + 1] = tag
  end
  equal(#tracks, 4, 'number of tracks')
  contains(tracks[1], 'kind="captions"', 'kind 1')
  contains(tracks[1], 'src="ok.vtt"', 'src 1')
  contains(tracks[1], 'srclang="en"', 'srclang 1')
  contains(tracks[1], 'label="English"', 'label 1')
  contains(tracks[2], 'srclang="fr"', 'srclang 2')
  contains(tracks[2], 'label="Français"', 'label 2')
  contains(tracks[3], 'kind="descriptions"', 'kind 3')
  contains(tracks[4], 'kind="chapters"', 'kind 4')
  for index, tag in ipairs(tracks) do
    equal(has_attribute(tag, 'srclang'), true, 'srclang ' .. index)
    equal(has_attribute(tag, 'label'), true, 'label ' .. index)
  end
end

cases['only-the-first-captions-track-is-the-default'] = function()
  local html = html_of(nil, { captions = 'ok.vtt,ok.fr.vtt', descriptions = 'ok.vtt' })
  local defaults = {}
  for tag in html:gmatch('<track[^>]*>') do
    defaults[#defaults + 1] = has_attribute(tag, 'default')
  end
  equal(defaults[1], true, 'first captions track')
  equal(defaults[2], false, 'second captions track')
  equal(defaults[3], false, 'descriptions track')
end

cases['a-language-with-no-known-name-keeps-its-tag-as-label'] = function()
  pandoc.system.with_temporary_directory('clip-html', function(dir)
    helpers.write(pandoc.path.join({ dir, 'demo.mp4' }), 'video')
    helpers.write(pandoc.path.join({ dir, 'demo.pt-BR.vtt' }), 'WEBVTT')
    with_writer(nil, function(writer, core)
      local clip = core.parse(
        helpers.args({ 'muted' }), helpers.kwargs({ src = 'demo.mp4', captions = 'demo.pt-BR.vtt' }), {}, dir)
      local track = tag_of(writer.render(clip).text, 'track')
      contains(track, 'srclang="pt-BR"', 'srclang')
      contains(track, 'label="pt-BR"', 'label')
    end)
  end)
end

cases['the-description-is-in-details-and-the-video-points-at-it'] = function()
  local html = html_of(nil, { description = 'A menu opens, then <closes>.' })
  local id = tag_of(html, 'video'):match('aria%-describedby="([^"]+)"')
  if id == nil then
    error('the video has no aria-describedby')
  end
  local details = html:match('<details class="clip%-details clip%-description">.-</details>')
  if details == nil then
    error('no description <details>')
  end
  contains(details, '<summary>Description</summary>', 'summary')
  contains(details, 'id="' .. id .. '"', 'target of aria-describedby')
  contains(details, 'A menu opens, then &lt;closes&gt;.', 'escaped description')
end

cases['a-clip-with-no-description-has-no-aria-describedby'] = function()
  pandoc.system.with_temporary_directory('clip-html', function(dir)
    helpers.write(pandoc.path.join({ dir, 'demo.mp4' }), 'video')
    with_writer(nil, function(writer, core)
      local clip = core.parse(helpers.args(), helpers.kwargs({ src = 'demo.mp4' }), {}, dir)
      local html = writer.render(clip).text
      local video = tag_of(html, 'video')
      equal(has_attribute(video, 'aria-describedby'), false, 'aria-describedby')
      equal(has_attribute(video, 'aria-label'), false, 'aria-label')
      lacks(html, '<details', 'details')
      lacks(html, '<img', 'print image')
      lacks(html, '<figcaption', 'figcaption')
    end)
  end)
end

cases['the-transcript-text-is-in-details'] = function()
  local html = html_of(nil, { transcript = 'No one speaks & nothing sounds.' })
  local details = html:match('<details class="clip%-details clip%-transcript">.-</details>')
  if details == nil then
    error('no transcript <details>')
  end
  contains(details, '<summary>Transcript</summary>', 'summary')
  contains(details, 'No one speaks &amp; nothing sounds.', 'transcript')
end

cases['a-transcript-file-is-read-into-the-page'] = function()
  local html = html_of(nil, { transcript = 'ok.txt' })
  local details = html:match('<details class="clip%-details clip%-transcript">.-</details>') or ''
  contains(details, '<p>The clip has no sound.</p>', 'first paragraph')
  contains(details, '<p>A blue square stays still for one second.</p>', 'second paragraph')
  lacks(details, 'ok.txt', 'file name')
end

cases['a-transcript-file-that-does-not-exist-is-an-error'] = function()
  raises(function() html_of(nil, { transcript = 'missing.txt' }) end,
    { 'missing.txt', 'page.qmd', 'transcript' }, 'missing transcript')
end

cases['the-summaries-follow-the-language-of-the-document'] = function()
  local html = html_of(nil, { description = 'Texte.', transcript = 'Texte.' }, { lang = 'fr' })
  contains(html, '<summary>Description</summary>', 'description in French')
  contains(html, '<summary>Transcription</summary>', 'transcript in French')
  html = html_of(nil, { transcript = 'Text.' }, { lang = 'de-CH' })
  contains(html, '<summary>Transkript</summary>', 'a regional tag uses its language')
  html = html_of(nil, { transcript = 'Text.' }, { lang = 'es' })
  contains(html, '<summary>Transcripción</summary>', 'transcript in Spanish')
  html = html_of(nil, { transcript = 'Text.' }, { lang = 'xx' })
  contains(html, '<summary>Transcript</summary>', 'an unknown language uses English')
end

cases['the-language-values-of-the-document-replace-the-summaries'] = function()
  local html = html_of(nil, { description = 'Text.' }, { lang = 'fr' }, { ['clip-description'] = 'What happens' })
  contains(html, '<summary>What happens</summary>', 'override')
end

cases['two-clips-have-different-ids'] = function()
  with_writer(nil, function(writer, core)
    local function one()
      local clip = core.parse(helpers.args(), helpers.kwargs({ src = 'ok.mp4' }), {}, fixtures)
      local html = writer.render(clip).text
      return html:match('<div class="clip[^"]*" id="([^"]+)"'), tag_of(html, 'video'):match('aria%-describedby="([^"]+)"'), html
    end
    local first_id, first_target, first_html = one()
    local second_id, second_target, second_html = one()
    if first_id == nil or first_target == nil or second_id == nil or second_target == nil then
      error('a clip has no id or no aria-describedby')
    end
    if first_id == second_id or first_target == second_target then
      error('the two clips share an id: ' .. first_id .. ', ' .. first_target)
    end
    contains(first_html, 'id="' .. first_target .. '"', 'first target')
    contains(second_html, 'id="' .. second_target .. '"', 'second target')
  end)
end

cases['the-poster-is-on-the-video-and-in-a-print-image'] = function()
  local html = html_of(nil, { poster = 'ok.png', ['aria-label'] = 'A menu opens.' })
  contains(tag_of(html, 'video'), 'poster="ok.png"', 'poster')
  local image = tag_of(html, 'img')
  contains(image, 'class="clip-print"', 'class')
  contains(image, 'src="ok.png"', 'src')
  contains(image, 'alt="A menu opens."', 'alt')
  contains(html, 'class="clip clip-has-poster"', 'class of the clip')
end

cases['the-figcaption-is-the-last-element-of-the-figure'] = function()
  local html = html_of(nil, { figcaption = 'Open the menu & pick.', poster = 'ok.png' })
  contains(html, '<figcaption>Open the menu &amp; pick.</figcaption>\n</figure>', 'figcaption')
end

cases['the-clip-the-poster-and-the-tracks-are-resources-with-absolute-paths'] = function()
  local _, stub = html_of(nil, { poster = 'ok.png', captions = 'ok.vtt,ok.fr.vtt', chapters = 'ok.vtt' })
  local seen = {}
  for _, path in ipairs(stub.resources) do
    equal(pandoc.path.is_absolute(path), true, 'absolute path ' .. path)
    seen[path] = true
  end
  for _, name in ipairs({ 'ok.mp4', 'ok.png', 'ok.vtt', 'ok.fr.vtt' }) do
    equal(seen[pandoc.path.join({ fixtures, name })], true, name)
  end
end

cases['a-remote-poster-is-not-a-resource'] = function()
  local html, stub = html_of(nil, { poster = 'https://example.com/ok.png' })
  contains(tag_of(html, 'video'), 'poster="https://example.com/ok.png"', 'poster')
  equal(#stub.resources, 1, 'resources')
  equal(stub.resources[1], pandoc.path.join({ fixtures, 'ok.mp4' }), 'only the clip file')
end

cases['a-poster-that-does-not-exist-is-an-error'] = function()
  raises(function() html_of(nil, { poster = 'missing.png' }) end,
    { 'missing.png', 'page.qmd', 'poster' }, 'missing poster')
end

cases['a-track-that-does-not-exist-is-an-error'] = function()
  raises(function() html_of(nil, { captions = 'missing.vtt' }) end,
    { 'missing.vtt', 'page.qmd', 'captions' }, 'missing track')
end

cases['a-path-from-the-project-root-is-written-from-the-page'] = function()
  pandoc.system.with_temporary_directory('clip-html', function(root)
    local dir = pandoc.path.join({ root, 'guide' })
    helpers.write(pandoc.path.join({ root, 'media', 'demo.mp4' }), 'video')
    helpers.write(pandoc.path.join({ root, 'media', 'demo.png' }), 'image')
    local stub = helpers.quarto_stub()
    stub.project = { directory = root }
    stub.doc.input_file = pandoc.path.join({ dir, 'page.qmd' })
    quarto = stub
    helpers.forget()
    local ok, err = pcall(function()
      local core = helpers.load('clip-core.lua')
      core.warn = function() end
      local clip = core.parse(
        helpers.args(), helpers.kwargs({ src = '/media/demo.mp4', poster = '/media/demo.png' }), {}, dir)
      local html = helpers.load('clip-html.lua').render(clip).text
      contains(tag_of(html, 'source'), 'src="../media/demo.mp4"', 'src')
      contains(tag_of(html, 'video'), 'poster="../media/demo.png"', 'poster')
      equal(stub.resources[1], pandoc.path.join({ root, 'media', 'demo.mp4' }), 'clip resource')
      equal(stub.resources[2], pandoc.path.join({ root, 'media', 'demo.png' }), 'poster resource')
    end)
    quarto = nil
    if not ok then
      error(err, 0)
    end
  end)
end

cases['the-script-and-the-style-sheet-are-one-dependency'] = function()
  with_writer(nil, function(writer, core, stub)
    for _ = 1, 2 do
      writer.render(core.parse(helpers.args(), helpers.kwargs({ src = 'ok.mp4' }), {}, fixtures))
    end
    equal(#stub.dependencies, 1, 'number of dependencies')
    local dependency = stub.dependencies[1]
    equal(dependency.name, 'clip', 'name')
    equal(dependency.scripts[1], 'clip.js', 'script')
    equal(dependency.stylesheets[1], 'clip.css', 'style sheet')
    for _, name in ipairs({ 'clip.js', 'clip.css' }) do
      local file = io.open(pandoc.path.join({ helpers.root, '_extensions', 'clip', name }), 'r')
      if file == nil then
        error(name .. ' does not exist')
      end
      file:close()
    end
  end)
end

return cases
