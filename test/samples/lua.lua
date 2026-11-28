local M = {}

function M.add(a, b)
  return a + b
end

for i = 1, 3 do
  print(("%d"):format(M.add(i, 1)))
end

return M
