-- Tests: rm_core_bridge/lib (Crypto, Validierung, SQL-Splitter, kanonisches JSON, Geometrie)
local root = 'resources/[rm]/rm_core_bridge/'
dofile(root .. 'lib/shared.lua')
dofile(root .. 'lib/server.lua')

print('== lib: Crypto')
Check('sha256 leer', RM.Crypto.Sha256('') == 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855')
Check('sha256 abc', RM.Crypto.Sha256('abc') == 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad')
Check('sha256 2 Bloecke', RM.Crypto.Sha256('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')
    == '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1')
Check('hmac rfc', RM.Crypto.Hmac('key', 'The quick brown fox jumps over the lazy dog')
    == 'f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8')
Check('token laenge', #RM.Crypto.Token() == 32)
Check('token eindeutig', RM.Crypto.Token() ~= RM.Crypto.Token())
Check('equals', RM.Crypto.Equals('abc', 'abc') and not RM.Crypto.Equals('abc', 'abd'))

print('== lib: Validierung')
Check('int ok', RM.V.Int(5, 1, 10) == 5)
Check('int float ganz', RM.V.Int(5.0) == 5)
Check('int float bruch', RM.V.Int(5.5) == nil)
Check('int nan', RM.V.Int(0 / 0) == nil)
Check('int inf', RM.V.Int(math.huge) == nil)
Check('int range', RM.V.Int(11, 1, 10) == nil)
Check('int negativ', RM.V.Int(-1, 1) == nil)
Check('key ok', RM.V.Key('law.cuff') == 'law.cuff')
Check('key upper', RM.V.Key('Law') == nil)
Check('key inj', RM.V.Key("x'; DROP") == nil)
Check('text strip', RM.V.Text('<b>Hallo</b>\n') == 'bHallo/b')

print('== lib: Geld-Format')
Check('fmt', RM.FormatMoney(12345) == '$123.45')
Check('fmt neg', RM.FormatMoney(-5) == '-$0.05')

print('== lib: SQL-Splitter')
local stmts = RM.SplitSQL([[
-- Kommentar ; mit Semikolon
CREATE TABLE a (x VARCHAR(5) DEFAULT 'a;b');
/* block ; */ INSERT INTO a VALUES ("x;y");
# hash-kommentar ;
SELECT `we;ird` FROM a
]])
Check('split anzahl', #stmts == 3, #stmts)
Check('split quote', stmts[1]:find("'a;b'", 1, true) ~= nil)
Check('split dquote', stmts[2]:find('"x;y"', 1, true) ~= nil)
Check('split backtick', stmts[3]:find('`we;ird`', 1, true) ~= nil)

print('== lib: Kanonisches JSON')
Check('canon sort', RM.CanonicalJSON({ b = 1, a = { 2, 3 } }) == '{"a":[2,3],"b":1}')
Check('canon ignore', RM.CanonicalJSON({ a = 1, created = 5 }, { created = true }) == '{"a":1}')

print('== lib: Geometrie / Regionen')
local regions = {
    { key = 'new_austin', bounds = { maxX = -2000, maxY = -1700 } },
    { key = 'new_hanover', bounds = { minX = -800, minY = 100 } },
    { key = 'west_elizabeth' },
}
Check('region armadillo', RM.GetRegionAt({ x = -3685, y = -2623 }, regions) == 'new_austin')
Check('region valentine', RM.GetRegionAt({ x = -297, y = 791 }, regions) == 'new_hanover')
Check('region blackwater', RM.GetRegionAt({ x = -813, y = -1324 }, regions) == 'west_elizabeth')
local sq = { { x = 0, y = 0 }, { x = 10, y = 0 }, { x = 10, y = 10 }, { x = 0, y = 10 } }
Check('poly innen', RM.PointInPoly(5, 5, sq))
Check('poly aussen', not RM.PointInPoly(15, 5, sq))

print('== lib: Rate-Limit')
Check('rl 1', RM.RateLimit(1, 'k', 2, 1000))
Check('rl 2', RM.RateLimit(1, 'k', 2, 1000))
Check('rl 3 blockiert', not RM.RateLimit(1, 'k', 2, 1000))
AdvanceTimer(2000)
Check('rl reset', RM.RateLimit(1, 'k', 2, 1000))
