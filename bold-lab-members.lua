-- Bolds lab members' names in the rendered bibliography.
-- This filter runs citeproc itself, then bolds names, so the page sets
-- `citeproc: false` to stop Quarto from running it a second time.
-- The names to bold come from the `lab-members` list in the page's front matter,
-- each written as "Family, Initials" (e.g. "van den Bosch, M.").

local members = {}

local function words(s)
  local t = {}
  for w in s:gmatch("%S+") do t[#t + 1] = w end
  return t
end

-- strip trailing punctuation (",", ".", ";") for comparison, but keep a
-- trailing "." that belongs to an initial like "L."
local function core(w, keep_period)
  local c = w:gsub("[,;]+$", "")
  if not keep_period then c = c:gsub("%.+$", "") end
  return c
end

local function Meta(meta)
  if meta["lab-members"] then
    for _, m in ipairs(meta["lab-members"]) do
      local s = pandoc.utils.stringify(m)
      local fam, giv = s:match("^(.-),%s*(.+)$")
      if fam then
        local f, g = words(fam), words(giv)
        -- "Family, G. I."  (first author) and "G. I. Family" (others)
        local a, b = {}, {}
        for _, w in ipairs(f) do a[#a + 1] = w end
        for _, w in ipairs(g) do a[#a + 1] = w end
        for _, w in ipairs(g) do b[#b + 1] = w end
        for _, w in ipairs(f) do b[#b + 1] = w end
        members[#members + 1] = { a = a, b = b, nfam = #f }
      end
    end
  end
end

-- Does the sequence of Str tokens starting at inlines[i] match pattern?
-- Returns index of the last matched inline, or nil.
local function match_at(inl, i, pat)
  local j, k = i, 1
  while k <= #pat do
    local el = inl[j]
    if not el then return nil end
    if el.t == "Space" then
      if k == 1 then return nil end
      j = j + 1
    elseif el.t == "Str" then
      local want = pat[k]
      local is_initial = want:match("%.$")
      local got = core(el.text, is_initial)
      if is_initial then got = got:gsub("%.$", "") .. "." end
      if got ~= core(want, is_initial) and got ~= want then return nil end
      k = k + 1
      if k <= #pat then j = j + 1 end
    else
      return nil
    end
  end
  return j
end

local function bold_inlines(inl)
  local out = pandoc.List()
  local i = 1
  while i <= #inl do
    local done = false
    for _, m in ipairs(members) do
      for _, pat in ipairs({ m.a, m.b }) do
        local last = match_at(inl, i, pat)
        if last then
          local span = pandoc.List()
          for x = i, last do span:insert(inl[x]) end
          -- move trailing punctuation off the last token so it isn't bolded
          -- (but keep the period of a final initial, e.g. "Z. L.")
          local tail = nil
          local lastel = span[#span]
          local trail = pat[#pat]:match("%.$") and "([,;]+)$" or "([,;.]+)$"
          local text, punct = lastel.text:match("^(.-)" .. trail)
          if text then
            span[#span] = pandoc.Str(text)
            tail = pandoc.Str(punct)
          end
          out:insert(pandoc.Strong(span))
          if tail then out:insert(tail) end
          i = last + 1
          done = true
          break
        end
      end
      if done then break end
    end
    if not done then
      out:insert(inl[i])
      i = i + 1
    end
  end
  return out
end

local function Div(div)
  if div.classes:includes("csl-entry") then
    -- walk every list of inlines, since newer pandoc versions wrap the
    -- author names in a Span inside the paragraph
    return div:walk({
      Inlines = function(inl) return bold_inlines(inl) end,
    })
  end
end

function Pandoc(doc)
  Meta(doc.meta)
  doc = pandoc.utils.citeproc(doc)
  return doc:walk({ Div = Div })
end
