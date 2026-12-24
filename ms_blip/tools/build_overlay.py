#!/usr/bin/env python3
"""Erzeugt overlay.gfx: zeichnet eigene Bilder als Blip-Symbole auf Karte und Minimap.

FiveM lädt die Datei per AddMinimapOverlay in die Kartenebene des Spiels. Deren
Koordinaten sind Weltkoordinaten (y umgekehrt). Das ActionScript steht unten als
Python-Syntax und wird in Flash-Bytecode (AVM1, Flash 8) übersetzt.

Aufruf:  python3 tools/build_overlay.py overlay.gfx
"""
import ast
import struct
import sys

SOURCE = '''
def FIND(id):
    i = 0
    while i < this.icons.length:
        if this.icons[i].iconId == id:
            return this.icons[i]
        i = i + 1
    return null

def SET_ICON(id, txd, txn, x, y, size):
    url = "img://" + txd + "/" + txn
    icon = this.FIND(id)
    if icon == null:
        depth = this.root.getNextHighestDepth()
        icon = this.root.createEmptyMovieClip("icon" + depth, depth)
        icon.iconId = id
        icon.url = ""
        this.icons.push(icon)
    icon._x = x
    icon._y = 0 - y
    icon.size = size
    if icon.url != url:
        icon.url = url
        icon.base = 0
        icon._visible = false
        icon.createEmptyMovieClip("holder", 1)
        icon.loader = new(MovieClipLoader)
        icon.loader.addListener(this.listener)
        icon.loader.loadClip(url, icon.holder)

def REMOVE_ICON(id):
    i = 0
    while i < this.icons.length:
        if this.icons[i].iconId == id:
            this.icons[i].removeMovieClip()
            this.icons.splice(i, 1)
            return null
        i = i + 1

def IS_DRAWN(id):
    icon = this.FIND(id)
    if icon == null:
        return 0
    return icon.base

def LOADED(target):
    target._x = 0 - target._width / 2
    target._y = 0 - target._height / 2
    icon = target._parent
    icon.base = target._height
    if target._width > target._height:
        icon.base = target._width
    icon._visible = true

def FAILED(target):
    target._parent.url = ""

def UPDATE():
    icons = this.TIMELINE.icons
    i = 0
    while i < icons.length:
        icon = icons[i]
        if icon.base > 0:
            a = {"x": icon._x - 50, "y": icon._y}
            b = {"x": icon._x + 50, "y": icon._y}
            this.localToGlobal(a)
            this.localToGlobal(b)
            dx = b.x - a.x
            dy = b.y - a.y
            zoom = Math.sqrt(dx * dx + dy * dy) / 100
            if zoom > 0:
                scale = icon.size * 100 / (icon.base * zoom)
                icon._xscale = scale
                icon._yscale = scale
                icon._rotation = 0 - Math.atan2(dy, dx) * 180 / Math.PI
        i = i + 1

this.TIMELINE = {"root": this, "icons": [], "listener": {}}
this.TIMELINE.FIND = FIND
this.TIMELINE.SET_ICON = SET_ICON
this.TIMELINE.REMOVE_ICON = REMOVE_ICON
this.TIMELINE.IS_DRAWN = IS_DRAWN
this.TIMELINE.listener.onLoadInit = LOADED
this.TIMELINE.listener.onLoadError = FAILED
this.onEnterFrame = UPDATE
'''

BINARY = {ast.Add: 0x47, ast.Sub: 0x0B, ast.Mult: 0x0C, ast.Div: 0x0D}
CONSTANTS = {'null': b'\x02', 'true': b'\x05\x01', 'false': b'\x05\x00'}


class Compiler:
    def __init__(self):
        self.pool = []

    def push(self, value):
        if isinstance(value, str):
            if value not in self.pool:
                self.pool.append(value)
            data = b'\x09' + struct.pack('<H', self.pool.index(value))
        else:
            data = b'\x07' + struct.pack('<i', value)
        return self.action(0x96, data)

    @staticmethod
    def action(code, data=b''):
        return bytes([code]) + (struct.pack('<H', len(data)) + data if code >= 0x80 else b'')

    def block(self, statements, scope):
        return b''.join(self.statement(s, scope) for s in statements)

    def statement(self, node, scope):
        if isinstance(node, ast.Assign):
            target = node.targets[0]
            value = self.expression(node.value)
            if isinstance(target, ast.Name):
                # In Funktionen als lokale Variable, sonst auf der Zeitleiste
                return self.push(target.id) + value + self.action(0x3C if scope else 0x1D)
            return self.reference(target) + value + self.action(0x4F)
        if isinstance(node, ast.Expr):
            return self.expression(node.value) + self.action(0x17)
        if isinstance(node, ast.Return):
            return self.expression(node.value) + self.action(0x3E)
        if isinstance(node, ast.If):
            body = self.block(node.body, scope)
            return self.expression(node.test) + b'\x12' + self.action(0x9D, struct.pack('<h', len(body))) + body
        if isinstance(node, ast.While):
            body = self.block(node.body, scope)
            test = self.expression(node.test) + b'\x12' + self.action(0x9D, struct.pack('<h', len(body) + 5))
            return test + body + self.action(0x99, struct.pack('<h', -(len(test) + len(body) + 5)))
        if isinstance(node, ast.FunctionDef):
            body = self.block(node.body, True)
            names = [arg.arg for arg in node.args.args]
            header = b'\0' + struct.pack('<H', len(names)) + b''.join(n.encode() + b'\0' for n in names)
            function = self.action(0x9B, header + struct.pack('<H', len(body))) + body
            return self.push(node.name) + function + self.action(0x1D)
        raise SyntaxError(ast.dump(node))

    def reference(self, node):
        """Legt Objekt und Schlüssel auf den Stapel."""
        key = self.push(node.attr) if isinstance(node, ast.Attribute) else self.expression(node.slice)
        return self.expression(node.value) + key

    def arguments(self, nodes):
        return b''.join(self.expression(n) for n in reversed(nodes)) + self.push(len(nodes))

    def expression(self, node):
        if isinstance(node, ast.Constant):
            return self.push(node.value)
        if isinstance(node, ast.Name):
            if node.id in CONSTANTS:
                return self.action(0x96, CONSTANTS[node.id])
            return self.push(node.id) + b'\x1C'
        if isinstance(node, (ast.Attribute, ast.Subscript)):
            return self.reference(node) + b'\x4E'
        if isinstance(node, ast.BinOp):
            return self.expression(node.left) + self.expression(node.right) + bytes([BINARY[type(node.op)]])
        if isinstance(node, ast.Compare):
            code = {ast.Lt: b'\x48', ast.Gt: b'\x67', ast.Eq: b'\x49', ast.NotEq: b'\x49\x12'}[type(node.ops[0])]
            return self.expression(node.left) + self.expression(node.comparators[0]) + code
        if isinstance(node, ast.Call):
            if isinstance(node.func, ast.Name) and node.func.id == 'new':
                return self.arguments(node.args[1:]) + self.push(node.args[0].id) + b'\x40'
            return self.arguments(node.args) + self.reference(node.func) + b'\x52'
        if isinstance(node, ast.Dict):
            pairs = b''.join(self.expression(k) + self.expression(v) for k, v in zip(node.keys, node.values))
            return pairs + self.push(len(node.keys)) + b'\x43'
        if isinstance(node, ast.List):
            return self.arguments(node.elts) + b'\x42'
        raise SyntaxError(ast.dump(node))

    def compile(self, source):
        code = self.block(ast.parse(source).body, False)
        pool = struct.pack('<H', len(self.pool)) + b''.join(s.encode() + b'\0' for s in self.pool)
        return self.action(0x88, pool) + code + b'\0'


def tag(code, data=b''):
    if len(data) < 63:
        return struct.pack('<H', code << 6 | len(data)) + data
    return struct.pack('<HI', code << 6 | 63, len(data)) + data


def rect(width, height):
    values = (0, width * 20, 0, height * 20)
    bits = max(v.bit_length() for v in values) + 1
    text = f'{bits:05b}' + ''.join(f'{v:0{bits}b}' for v in values)
    text += '0' * (-len(text) % 8)
    return bytes(int(text[i:i + 8], 2) for i in range(0, len(text), 8))


def build():
    name = b'MS_BLIP'
    exporter = struct.pack('<HIHBB', 0x036F, 0x10, 0x0E, 0, len(name)) + name + struct.pack('<H', 0)
    body = rect(1280, 720) + struct.pack('<HH', 30 << 8, 1)
    body += tag(1000, exporter) + tag(69, struct.pack('<I', 0)) + tag(9, b'\0\0\0')
    body += tag(12, Compiler().compile(SOURCE)) + tag(1) + tag(0)
    return b'GFX\x08' + struct.pack('<I', len(body) + 8) + body


if __name__ == '__main__':
    with open(sys.argv[1], 'wb') as file:
        file.write(build())
