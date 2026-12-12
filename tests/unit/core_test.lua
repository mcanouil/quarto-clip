--- Clip - Unit tests of the core module
--- @module "core_test"
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil
--- @brief Tests of `parse`, `validate` and `sidecar` in `clip-core.lua`.
--- @description Each case is a function that passes when it does not raise.

local helpers = require('helpers')
local equal, contains, raises = helpers.equal, helpers.contains, helpers.raises
local args, kwargs = helpers.args, helpers.kwargs
local fixtures = helpers.fixtures

--- Load a fresh core module that records its warnings.
--- @return table core
--- @return string[] warnings
local function load_core()
  local core = helpers.load('clip-core.lua')
  local warnings = {}
  core.warn = function(message)
    warnings[#warnings + 1] = message
  end
  return core, warnings
end

--- Run `fn` with a stand-in for the `quarto` global, then remove it.
--- @param stub table
--- @param fn function
local function with_quarto(stub, fn)
  quarto = stub
  local ok, err = pcall(fn)
  quarto = nil
  if not ok then
    error(err, 0)
  end
end

--- Run `fn` in a new directory that holds `demo.mp4`.
--- @param fn fun(dir: string)
local function with_clip_dir(fn)
  pandoc.system.with_temporary_directory('clip-core', function(dir)
    helpers.write(pandoc.path.join({ dir, 'demo.mp4' }), 'video')
    fn(dir)
  end)
end

local cases = {}

cases['parse-reads-bare-flags-from-args'] = function()
  local core = load_core()
  local clip = core.parse(args({ 'autoplay', 'loop', 'strict' }), kwargs({ src = 'ok.mp4' }), {}, fixtures)
  equal(clip.autoplay, true, 'autoplay')
  equal(clip.loop, true, 'loop')
  equal(clip.strict, true, 'strict')
end

cases['parse-flags-default-to-false'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({ src = 'ok.mp4' }), {}, fixtures)
  equal(clip.autoplay, false, 'autoplay')
  equal(clip.loop, false, 'loop')
  equal(clip.muted, false, 'muted')
  equal(clip.strict, false, 'strict')
end

cases['parse-reads-flags-written-as-values'] = function()
  local core = load_core()
  local clip = core.parse(args({ 'loop' }), kwargs({ src = 'ok.mp4', autoplay = 'true', loop = 'false' }), {}, fixtures)
  equal(clip.autoplay, true, 'autoplay=true')
  equal(clip.loop, false, 'loop=false beats the bare flag')
end

cases['parse-rejects-a-flag-value-that-is-not-true-or-false'] = function()
  local core = load_core()
  raises(function()
    core.parse(args(), kwargs({ src = 'ok.mp4', loop = 'yes' }), {}, fixtures)
  end, { 'loop', '"yes"', 'true', 'false' }, 'flag value')
end

cases['parse-accepts-the-controls-flag'] = function()
  local core = load_core()
  local clip = core.parse(args({ 'controls' }), kwargs({ src = 'ok.mp4' }), {}, fixtures)
  equal(clip.src_rel, 'ok.mp4', 'the clip is parsed')
end

cases['parse-reads-src-from-a-bare-argument'] = function()
  local core = load_core()
  local clip = core.parse(args({ 'ok.mp4', 'loop' }), kwargs(), {}, fixtures)
  equal(clip.src_rel, 'ok.mp4', 'src_rel')
  equal(clip.src, pandoc.path.join({ fixtures, 'ok.mp4' }), 'src')
  equal(clip.loop, true, 'loop')
end

cases['parse-accepts-the-same-src-written-twice'] = function()
  local core = load_core()
  local clip = core.parse(args({ 'ok.mp4' }), kwargs({ src = 'ok.mp4' }), {}, fixtures)
  equal(clip.src_rel, 'ok.mp4', 'src_rel')
end

cases['parse-rejects-two-different-clip-files'] = function()
  local core = load_core()
  raises(function()
    core.parse(args({ 'ok.mp4' }), kwargs({ src = 'other.mp4' }), {}, fixtures)
  end, { '"ok.mp4"', '"other.mp4"', 'one clip file' }, 'bare argument and src')
  raises(function()
    core.parse(args({ 'ok.mp4', 'other.mp4' }), kwargs(), {}, fixtures)
  end, { '"ok.mp4"', '"other.mp4"', 'one clip file' }, 'two bare arguments')
end

cases['parse-mutes-a-clip-that-plays-on-its-own'] = function()
  local core = load_core()
  equal(core.parse(args({ 'autoplay' }), kwargs({ src = 'ok.mp4' }), {}, fixtures).muted, true, 'autoplay')
  equal(core.parse(args({ 'loop' }), kwargs({ src = 'ok.mp4' }), {}, fixtures).muted, true, 'loop')
  equal(core.parse(args({ 'muted' }), kwargs({ src = 'ok.mp4' }), {}, fixtures).muted, true, 'muted')
end

cases['parse-reads-values-from-kwargs'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({
    src = 'ok.mp4',
    poster = 'ok.png',
    href = 'https://example.com/ok.mp4',
    figcaption = 'A caption.',
    preload = 'metadata',
    start = '2',
    width = '640',
    height = '50%',
  }), {}, fixtures)
  equal(clip.poster, 'ok.png', 'poster')
  equal(clip.href, 'https://example.com/ok.mp4', 'href')
  equal(clip.figcaption, 'A caption.', 'figcaption')
  equal(clip.preload, 'metadata', 'preload')
  equal(clip.start, '2', 'start')
  equal(clip.width, '640', 'width')
  equal(clip.height, '50%', 'height')
end

cases['parse-leaves-missing-values-nil'] = function()
  local core = load_core()
  with_clip_dir(function(dir)
    local clip = core.parse(args(), kwargs({ src = 'demo.mp4' }), {}, dir)
    for _, field in ipairs({
      'poster', 'aria_label', 'description', 'transcript', 'href', 'figcaption',
      'preload', 'start', 'width', 'height', 'duration',
    }) do
      equal(clip[field], nil, field)
    end
    equal(#clip.captions, 0, 'captions')
    equal(#clip.descriptions, 0, 'descriptions')
    equal(#clip.chapters, 0, 'chapters')
  end)
end

cases['parse-keeps-a-missing-src-empty'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs(), {}, fixtures)
  equal(clip.src, nil, 'src')
  equal(clip.src_rel, nil, 'src_rel')
end

cases['parse-aria-label-beats-title-and-alt'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({
    src = 'ok.mp4', ['aria-label'] = 'Label', title = 'Title', alt = 'Alt',
  }), {}, fixtures)
  equal(clip.aria_label, 'Label', 'aria_label')
end

cases['parse-title-beats-alt'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({ src = 'ok.mp4', title = 'Title', alt = 'Alt' }), {}, fixtures)
  equal(clip.aria_label, 'Title', 'aria_label')
end

cases['parse-alt-names-the-clip'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({ src = 'ok.mp4', alt = 'Alt' }), {}, fixtures)
  equal(clip.aria_label, 'Alt', 'aria_label')
end

cases['parse-fills-empty-options-from-the-sidecar'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({ src = 'ok.mp4' }), {}, fixtures)
  equal(clip.aria_label, 'A blue square that stays still for one second.', 'aria_label')
  contains(clip.description, 'blue square on a plain background', 'description')
  equal(clip.transcript, 'The clip has no sound.', 'transcript')
  equal(clip.duration, 1, 'duration')
end

cases['parse-keeps-an-option-over-the-sidecar'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({
    src = 'ok.mp4', alt = 'Mine', description = 'My description.', transcript = 'My transcript.',
  }), {}, fixtures)
  equal(clip.aria_label, 'Mine', 'aria_label')
  equal(clip.description, 'My description.', 'description')
  equal(clip.transcript, 'My transcript.', 'transcript')
  equal(clip.duration, 1, 'duration still comes from the sidecar')
end

cases['parse-fills-only-the-fields-the-sidecar-holds'] = function()
  local core = load_core()
  with_clip_dir(function(dir)
    helpers.write(pandoc.path.join({ dir, 'demo.json' }), '{"duration": 3.5}')
    local clip = core.parse(args(), kwargs({ src = 'demo.mp4' }), {}, dir)
    equal(clip.duration, 3.5, 'duration')
    equal(clip.aria_label, nil, 'aria_label')
    equal(clip.description, nil, 'description')
  end)
end

cases['parse-resolves-src-against-the-input-directory'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({ src = 'ok.mp4' }), {}, fixtures)
  equal(clip.src, pandoc.path.join({ fixtures, 'ok.mp4' }), 'src')
  equal(clip.src_rel, 'ok.mp4', 'src_rel')
  equal(clip.input_dir, fixtures, 'input_dir')
end

cases['parse-resolves-a-src-in-a-subfolder'] = function()
  local core = load_core()
  with_clip_dir(function(dir)
    helpers.write(pandoc.path.join({ dir, 'clips', 'sub.mp4' }), 'video')
    helpers.write(pandoc.path.join({ dir, 'clips', 'sub.json' }), '{"aria-label": "In a subfolder."}')
    local clip = core.parse(args(), kwargs({ src = 'clips/sub.mp4' }), {}, dir)
    equal(clip.src, pandoc.path.join({ dir, 'clips', 'sub.mp4' }), 'src')
    equal(clip.src_rel, 'clips/sub.mp4', 'src_rel')
    equal(clip.aria_label, 'In a subfolder.', 'the sidecar is read next to the clip')
  end)
end

cases['parse-resolves-a-leading-slash-against-the-input-directory'] = function()
  local core = load_core()
  with_clip_dir(function(dir)
    helpers.write(pandoc.path.join({ dir, 'clips', 'sub.mp4' }), 'video')
    helpers.write(pandoc.path.join({ dir, 'clips', 'sub.json' }), '{"aria-label": "From the root."}')
    local clip = core.parse(args(), kwargs({ src = '/clips/sub.mp4' }), {}, dir)
    equal(clip.src, pandoc.path.join({ dir, 'clips', 'sub.mp4' }), 'src')
    equal(clip.src_rel, '/clips/sub.mp4', 'src_rel')
    equal(clip.aria_label, 'From the root.', 'the sidecar is read next to the clip')
  end)
end

cases['parse-resolves-a-leading-slash-against-the-project-root'] = function()
  local core = load_core()
  with_clip_dir(function(dir)
    local page_dir = pandoc.path.join({ dir, 'guide' })
    helpers.write(pandoc.path.join({ dir, 'clips', 'sub.mp4' }), 'video')
    with_quarto({
      project = { directory = dir },
      doc = { input_file = pandoc.path.join({ page_dir, 'page.qmd' }) },
    }, function()
      local clip = core.parse(args(), kwargs({ src = '/clips/sub.mp4' }), {}, page_dir)
      equal(clip.src, pandoc.path.join({ dir, 'clips', 'sub.mp4' }), 'src')
      equal(clip.page, 'guide/page.qmd', 'the page is named from the project root')
    end)
  end)
end

cases['resolve-uses-the-same-rule-as-src'] = function()
  local core = load_core()
  equal(core.resolve('img/ok.png', '/site/guide'), pandoc.path.join({ '/site/guide', 'img', 'ok.png' }), 'relative')
  equal(core.resolve('/img/ok.png', '/site/guide'), pandoc.path.join({ '/site/guide', 'img', 'ok.png' }), 'leading slash')
end

cases['parse-reads-one-track'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({ src = 'ok.mp4', captions = 'ok.vtt' }), {}, fixtures)
  equal(#clip.captions, 1, 'count')
  equal(clip.captions[1].src, 'ok.vtt', 'src')
  equal(clip.captions[1].lang, 'en', 'lang')
  equal(clip.captions[1].label, 'en', 'label')
end

cases['parse-reads-the-track-language-from-the-document'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({ src = 'ok.mp4', chapters = 'ok.vtt' }), { lang = 'fr-FR' }, fixtures)
  equal(clip.chapters[1].lang, 'fr-FR', 'lang')
end

cases['parse-reads-the-track-language-from-the-file-name'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({
    src = 'ok.mp4', descriptions = 'vtt/ok.en.vtt, vtt/ok.pt-BR.vtt',
  }), { lang = 'fr' }, fixtures)
  equal(#clip.descriptions, 2, 'count')
  equal(clip.descriptions[1].src, 'vtt/ok.en.vtt', 'first src')
  equal(clip.descriptions[1].lang, 'en', 'first lang')
  equal(clip.descriptions[2].src, 'vtt/ok.pt-BR.vtt', 'second src')
  equal(clip.descriptions[2].lang, 'pt-BR', 'second lang')
end

cases['parse-reads-strict-from-the-project-options'] = function()
  local core = load_core()
  local meta = { extensions = { clip = { strict = true } } }
  equal(core.parse(args(), kwargs({ src = 'ok.mp4' }), meta, fixtures).strict, true, 'from the options')
  equal(core.parse(args(), kwargs({ src = 'ok.mp4', strict = 'false' }), meta, fixtures).strict, false,
    'the shortcode beats the options')
end

cases['sidecar-reads-the-json-next-to-the-clip'] = function()
  local core = load_core()
  local data = core.sidecar({ src = pandoc.path.join({ fixtures, 'ok.mp4' }) })
  equal(type(data), 'table', 'type')
  equal(data.duration, 1, 'duration')
  equal(data.transcript, 'The clip has no sound.', 'transcript')
end

cases['sidecar-is-nil-when-there-is-no-file'] = function()
  local core = load_core()
  with_clip_dir(function(dir)
    equal(core.sidecar({ src = pandoc.path.join({ dir, 'demo.mp4' }) }), nil, 'no sidecar')
    equal(core.sidecar({}), nil, 'no src')
  end)
end

cases['sidecar-raises-on-a-file-that-is-not-json'] = function()
  local core = load_core()
  with_clip_dir(function(dir)
    helpers.write(pandoc.path.join({ dir, 'demo.json' }), '{ not json')
    raises(function()
      core.sidecar({ src = pandoc.path.join({ dir, 'demo.mp4' }) })
    end, { 'demo.json', 'JSON' }, 'bad sidecar')
  end)
end

cases['sidecar-raises-on-json-that-is-not-an-object'] = function()
  local core = load_core()
  with_clip_dir(function(dir)
    helpers.write(pandoc.path.join({ dir, 'demo.json' }), '"text"')
    raises(function()
      core.sidecar({ src = pandoc.path.join({ dir, 'demo.mp4' }) })
    end, { 'demo.json', 'object' }, 'bad sidecar')
  end)
end

cases['validate-errors-on-a-missing-src-with-the-usage'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({ alt = 'Alt' }), {}, fixtures)
  clip.page = 'page.qmd'
  raises(function() core.validate(clip) end, { 'src', 'page.qmd', '{{< clip src=' }, 'missing src')
end

cases['validate-raises-when-quarto-replaces-the-global-error'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({ src = 'none.mp4', alt = 'Alt' }), {}, fixtures)
  local builtin_error = error
  error = function() end
  local ok, err = pcall(core.validate, clip)
  error = builtin_error
  equal(ok, false, 'validate raises')
  contains(err, 'does not exist', 'message')
  equal(tostring(err):sub(1, 13), 'The clip file', 'the message has no file position before it')
end

cases['validate-errors-on-a-file-that-does-not-exist'] = function()
  local core = load_core()
  local clip = core.parse(args(), kwargs({ src = 'clips/none.mp4', alt = 'Alt' }), {}, fixtures)
  clip.page = 'page.qmd'
  raises(function() core.validate(clip) end, { 'clips/none.mp4', 'page.qmd', 'does not exist' }, 'missing file')
end

cases['validate-errors-on-a-src-that-is-a-directory'] = function()
  local core = load_core()
  with_clip_dir(function(dir)
    pandoc.system.make_directory(pandoc.path.join({ dir, 'folder.mp4' }), true)
    local clip = core.parse(args(), kwargs({ src = 'folder.mp4', alt = 'Alt' }), {}, dir)
    raises(function() core.validate(clip) end, { 'folder.mp4', 'does not exist' }, 'directory')
  end)
end

cases['validate-passes-a-complete-clip-with-no-warning'] = function()
  local core, warnings = load_core()
  local clip = core.parse(args({ 'muted' }), kwargs({ src = 'ok.mp4' }), {}, fixtures)
  core.validate(clip)
  equal(#warnings, 0, 'warnings')
end

cases['validate-warns-on-a-missing-aria-label'] = function()
  local core, warnings = load_core()
  with_clip_dir(function(dir)
    local clip = core.parse(args({ 'muted' }), kwargs({ src = 'demo.mp4' }), {}, dir)
    clip.page = 'page.qmd'
    core.validate(clip)
    equal(#warnings, 1, 'warnings')
    contains(warnings[1], 'aria-label', 'names the option')
    contains(warnings[1], 'demo.mp4', 'names the file')
    contains(warnings[1], 'page.qmd', 'names the page')
  end)
end

cases['validate-warns-on-a-clip-with-sound-and-no-captions'] = function()
  local core, warnings = load_core()
  local clip = core.parse(args(), kwargs({ src = 'ok.mp4' }), {}, fixtures)
  clip.page = 'page.qmd'
  core.validate(clip)
  equal(#warnings, 1, 'warnings')
  contains(warnings[1], 'captions', 'names the option')
  contains(warnings[1], 'ok.mp4', 'names the file')
  contains(warnings[1], 'page.qmd', 'names the page')
end

cases['validate-accepts-a-clip-with-sound-and-captions'] = function()
  local core, warnings = load_core()
  local clip = core.parse(args(), kwargs({ src = 'ok.mp4', captions = 'ok.vtt' }), {}, fixtures)
  core.validate(clip)
  equal(#warnings, 0, 'warnings')
end

cases['validate-reports-both-warnings'] = function()
  local core, warnings = load_core()
  with_clip_dir(function(dir)
    core.validate(core.parse(args(), kwargs({ src = 'demo.mp4' }), {}, dir))
    equal(#warnings, 2, 'warnings')
  end)
end

cases['validate-strict-turns-a-missing-aria-label-into-an-error'] = function()
  local core, warnings = load_core()
  with_clip_dir(function(dir)
    local clip = core.parse(args({ 'muted', 'strict' }), kwargs({ src = 'demo.mp4' }), {}, dir)
    raises(function() core.validate(clip) end, { 'aria-label', 'demo.mp4' }, 'strict')
    equal(#warnings, 0, 'no warning is logged')
  end)
end

cases['validate-strict-turns-missing-captions-into-an-error'] = function()
  local core, warnings = load_core()
  local clip = core.parse(args({ 'strict' }), kwargs({ src = 'ok.mp4' }), {}, fixtures)
  raises(function() core.validate(clip) end, { 'captions', 'ok.mp4' }, 'strict')
  equal(#warnings, 0, 'no warning is logged')
end

cases['validate-strict-reports-every-finding-in-one-error'] = function()
  local core = load_core()
  with_clip_dir(function(dir)
    local clip = core.parse(args({ 'strict' }), kwargs({ src = 'demo.mp4' }), {}, dir)
    raises(function() core.validate(clip) end, { 'aria-label', 'captions' }, 'strict')
  end)
end

return cases
