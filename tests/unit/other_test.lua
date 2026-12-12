--- Clip - Unit tests of the writer for formats without video
--- @module "other_test"
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil
--- @brief Tests of `render` in `clip-other.lua`.
--- @description Each case is a function that passes when it does not raise.
--- A case reads the Pandoc blocks that `render` gives for one shortcode call,
--- or the Typst, LaTeX, Word or PowerPoint text that Pandoc writes from them.

local helpers = require('helpers')
local equal, contains, lacks, raises = helpers.equal, helpers.contains, helpers.lacks, helpers.raises
local fixtures = helpers.fixtures

--- @type string Path of the core module, as the writer loads it.
local CORE_PATH = pandoc.path.join({ helpers.root, '_extensions', 'clip', 'clip-core.lua' })

--- Run `fn` with a stand-in for the `quarto` global, then remove it.
--- The warnings of the core that the writer loads are recorded in `warnings`.
--- @param fn fun(writer: table, core: table, warnings: string[])
--- @param format string|nil The output format that `quarto.doc.is_format` accepts
local function with_writer(fn, format)
  quarto = helpers.quarto_stub()
  quarto.doc.is_format = function(name)
    return name == format
  end
  helpers.forget()
  local ok, err = pcall(function()
    local writer = helpers.load('clip-other.lua')
    local core = package.loaded[CORE_PATH]
    local warnings = {}
    core.warn = function(message)
      warnings[#warnings + 1] = message
    end
    fn(writer, core, warnings)
  end)
  quarto = nil
  if not ok then
    error(err, 0)
  end
end

--- Give the blocks of one shortcode call, written in a page of the fixtures directory.
--- @param flags string[]|nil Bare flags
--- @param options table<string, string>|nil Options. `src` is `ok.mp4` when it is not set
--- @param format string|nil The output format
--- @return pandoc.Blocks blocks
--- @return string[] warnings
local function blocks_of(flags, options, format)
  options = options or {}
  options.src = options.src or 'ok.mp4'
  local blocks, recorded
  with_writer(function(writer, core, warnings)
    local clip = core.parse(helpers.args(flags), helpers.kwargs(options), {}, fixtures)
    blocks = writer.render(clip)
    recorded = warnings
  end, format)
  return blocks, recorded
end

--- Find the first element of a type in the blocks.
--- @param blocks pandoc.Blocks
--- @param name string Element type, such as `Image` or `Link`
--- @return table|nil element
local function first(blocks, name)
  local found
  pandoc.Pandoc(blocks):walk({
    [name] = function(element)
      found = found or element
    end,
  })
  return found
end

--- Write the blocks with a Pandoc writer, from the fixtures directory, so
--- that the Word and PowerPoint writers can read the cover image.
--- @param blocks pandoc.Blocks
--- @param format string
--- @return string text
local function write(blocks, format)
  local text
  pandoc.system.with_working_directory(fixtures, function()
    text = pandoc.write(pandoc.Pandoc(blocks), format)
  end)
  return text
end

--- Read one file of a Word or PowerPoint archive.
--- @param bytes string The archive
--- @param pattern string Lua pattern of the file path
--- @return string xml
local function archive_file(bytes, pattern)
  for _, entry in ipairs(pandoc.zip.Archive(bytes).entries) do
    if entry.path:match(pattern) then
      return entry:contents()
    end
  end
  error('no file that matches "' .. pattern .. '" in the archive')
end

--- @type table<string, string> A clip with a cover image, a short name and a link.
local LINKED = { poster = 'ok.png', ['aria-label'] = 'A menu opens.', href = 'https://example.com/demo.mp4' }

local cases = {}

cases['render-returns-blocks'] = function()
  local blocks = blocks_of(nil, { poster = 'ok.png' })
  equal(pandoc.utils.type(blocks), 'Blocks', 'type')
end

cases['the-cover-image-has-the-short-name-as-alt-text'] = function()
  local image = first(blocks_of(nil, { poster = 'ok.png', ['aria-label'] = 'A menu opens.' }), 'Image')
  equal(image.src, 'ok.png', 'image source')
  equal(pandoc.utils.stringify(image.caption), 'A menu opens.', 'alt text')
end

cases['the-cover-image-is-not-linked-without-href'] = function()
  local blocks = blocks_of(nil, { poster = 'ok.png', ['aria-label'] = 'A menu opens.' })
  equal(first(blocks, 'Link'), nil, 'link')
end

cases['the-cover-image-is-linked-with-href'] = function()
  local link = first(blocks_of(nil, LINKED), 'Link')
  equal(link.target, 'https://example.com/demo.mp4', 'link target')
  equal(link.content[1].t, 'Image', 'link content')
end

cases['the-figcaption-is-a-line-after-the-image'] = function()
  local options = { poster = 'ok.png', figcaption = 'The menu of the app.' }
  local blocks = blocks_of(nil, options)
  equal(#blocks, 2, 'number of blocks')
  equal(blocks[1].t, 'Para', 'first block')
  equal(blocks[2].t, 'Para', 'second block')
  equal(pandoc.utils.stringify(blocks[2]), 'The menu of the app.', 'figcaption')
end

cases['no-figcaption-gives-one-block'] = function()
  equal(#blocks_of(nil, { poster = 'ok.png' }), 1, 'number of blocks')
end

cases['the-width-and-the-height-go-to-the-image'] = function()
  local image = first(blocks_of(nil, { poster = 'ok.png', width = '640', height = '50%' }), 'Image')
  equal(image.attributes.width, '640', 'width')
  equal(image.attributes.height, '50%', 'height')
end

cases['a-poster-path-from-the-project-root-is-written-from-the-page'] = function()
  pandoc.system.with_temporary_directory('clip-other', function(root)
    local page_dir = pandoc.path.join({ root, 'pages' })
    helpers.write(pandoc.path.join({ page_dir, 'demo.mp4' }), 'video')
    helpers.write(pandoc.path.join({ root, 'media', 'demo.png' }), 'image')
    quarto = helpers.quarto_stub()
    quarto.project = { directory = root }
    helpers.forget()
    local ok, err = pcall(function()
      local writer = helpers.load('clip-other.lua')
      local core = package.loaded[CORE_PATH]
      local clip = core.parse(helpers.args(), helpers.kwargs({ src = 'demo.mp4', poster = '/media/demo.png' }), {},
        page_dir)
      equal(first(writer.render(clip), 'Image').src, '../media/demo.png', 'image source')
    end)
    quarto = nil
    if not ok then
      error(err, 0)
    end
  end)
end

cases['a-remote-poster-is-written-as-it-is'] = function()
  local image = first(blocks_of(nil, { poster = 'https://example.com/demo.png' }), 'Image')
  equal(image.src, 'https://example.com/demo.png', 'image source')
end

cases['a-missing-poster-file-is-an-error'] = function()
  with_writer(function(writer, core)
    local clip = core.parse(helpers.args(), helpers.kwargs({ src = 'ok.mp4', poster = 'nothing.png' }), {}, fixtures)
    raises(function() writer.render(clip) end, { '"poster"', 'nothing.png', 'does not exist' }, 'missing poster')
  end)
end

cases['no-poster-warns-and-gives-the-short-name'] = function()
  local blocks, warnings = blocks_of(nil, { ['aria-label'] = 'A menu opens.' })
  equal(first(blocks, 'Image'), nil, 'image')
  equal(pandoc.utils.stringify(blocks[1]), 'A menu opens.', 'text')
  equal(#warnings, 1, 'number of warnings')
  contains(warnings[1], 'ok.mp4', 'warning names the clip')
  contains(warnings[1], 'poster', 'warning names the option')
end

cases['no-poster-links-the-short-name-with-href'] = function()
  local blocks = blocks_of(nil, { ['aria-label'] = 'A menu opens.', href = 'https://example.com/demo.mp4' })
  local link = first(blocks, 'Link')
  equal(link.target, 'https://example.com/demo.mp4', 'link target')
  equal(pandoc.utils.stringify(link.content), 'A menu opens.', 'link text')
end

cases['no-poster-and-no-short-name-gives-the-file-name'] = function()
  pandoc.system.with_temporary_directory('clip-other', function(dir)
    helpers.write(pandoc.path.join({ dir, 'demo.mp4' }), 'video')
    with_writer(function(writer, core)
      local clip = core.parse(helpers.args(), helpers.kwargs({ src = 'demo.mp4' }), {}, dir)
      equal(pandoc.utils.stringify(writer.render(clip)[1]), 'demo.mp4', 'text')
    end)
  end)
end

cases['no-poster-keeps-the-figcaption'] = function()
  local blocks = blocks_of(nil, { ['aria-label'] = 'A menu opens.', figcaption = 'The menu of the app.' })
  equal(#blocks, 2, 'number of blocks')
  equal(pandoc.utils.stringify(blocks[2]), 'The menu of the app.', 'figcaption')
end

cases['no-poster-with-strict-is-an-error'] = function()
  with_writer(function(writer, core)
    local clip = core.parse(helpers.args({ 'strict', 'muted' }), helpers.kwargs({ src = 'ok.mp4', ['aria-label'] = 'A.' }),
      {}, fixtures)
    raises(function() writer.render(clip) end, { 'ok.mp4', 'poster' }, 'strict')
  end)
end

cases['typst-writes-the-image-the-alt-text-and-the-link'] = function()
  local typst = write(blocks_of(nil, LINKED), 'typst')
  contains(typst, 'image("ok.png"', 'image')
  contains(typst, 'alt: "A menu opens."', 'alt text')
  contains(typst, '#link("https://example.com/demo.mp4")', 'link')
end

cases['latex-writes-the-image-and-the-link'] = function()
  local latex = write(blocks_of(nil, LINKED), 'latex')
  contains(latex, '\\href{https://example.com/demo.mp4}', 'link')
  contains(latex, '\\includegraphics', 'image')
  contains(latex, '{ok.png}', 'image file')
end

cases['word-writes-the-image-the-alt-text-and-the-link'] = function()
  local options = { poster = 'ok.png', ['aria-label'] = 'A menu opens.', href = 'https://example.com/demo.mp4',
    figcaption = 'The menu of the app.' }
  local docx = write(blocks_of(nil, options), 'docx')
  local xml = archive_file(docx, '^word/document%.xml$')
  contains(xml, 'descr="A menu opens."', 'alt text')
  contains(xml, '<w:hyperlink', 'link')
  contains(xml, '<a:blip', 'image')
  contains(xml, 'The menu of the app.', 'figcaption')
  contains(archive_file(docx, '^word/_rels/document%.xml%.rels$'), 'https://example.com/demo.mp4', 'link target')
end

cases['powerpoint-has-the-figcaption-before-the-image'] = function()
  local options = { poster = 'ok.png', figcaption = 'The menu of the app.' }
  local blocks = blocks_of(nil, options, 'pptx')
  equal(pandoc.utils.stringify(blocks[1]), 'The menu of the app.', 'first block')
  equal(blocks[2].content[1].t, 'Image', 'second block')
end

--- The PowerPoint writer of Pandoc 3.14 writes the image file name as the
--- `descr` of a picture, and shows the alternative text as a caption under it.
cases['powerpoint-writes-the-image-the-alt-text-and-the-link-on-one-slide'] = function()
  local options = { poster = 'ok.png', ['aria-label'] = 'A menu opens.', href = 'https://example.com/demo.mp4',
    figcaption = 'The menu of the app.' }
  local blocks = { pandoc.Header(2, 'Demo') }
  for _, block in ipairs(blocks_of(nil, options, 'pptx')) do
    blocks[#blocks + 1] = block
  end
  local pptx = write(pandoc.Blocks(blocks), 'pptx')
  local xml = archive_file(pptx, '^ppt/slides/slide1%.xml$')
  contains(xml, '<a:t>A menu opens.</a:t>', 'alt text as the caption')
  contains(xml, '<a:t>The menu of the app.</a:t>', 'figcaption on the slide')
  contains(xml, '<p:pic>', 'image')
  contains(xml, 'hlinkClick', 'link')
  contains(archive_file(pptx, '^ppt/slides/_rels/slide1%.xml%.rels$'), 'https://example.com/demo.mp4', 'link target')
end

cases['no-poster-in-typst-is-the-linked-text'] = function()
  local typst = write(blocks_of(nil, { ['aria-label'] = 'A menu opens.', href = 'https://example.com/demo.mp4' }),
    'typst')
  contains(typst, '#link("https://example.com/demo.mp4")[A menu opens.]', 'linked text')
  lacks(typst, 'image(', 'image')
end

return cases
