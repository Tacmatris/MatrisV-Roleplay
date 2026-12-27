// CodeWalker-XML -> RAGE-Binaerdateien, plus Rueckles-Pruefung und Dump fuer die Vorschau.
using System.Globalization; using System.Text; using System.Xml; using CodeWalker.GameFiles;
CultureInfo.DefaultThreadCurrentCulture = CultureInfo.CurrentCulture = CultureInfo.InvariantCulture;
var mode = args[0];
foreach (var n in new[] { "default", "spec", "normal_spec", "normal_spec_alpha", "emissive", "emissivenight_geomnightonly", "cutout_fence" }) JenkIndex.Ensure(n + ".sps");
if (mode == "build") {                       // build <xmldir> <ddsdir> <outdir>
    var files = Directory.GetFiles(args[1], "*.xml"); int err = 0, done = 0; Directory.CreateDirectory(args[3]);
    Parallel.ForEach(files, new ParallelOptions { MaxDegreeOfParallelism = 4 }, f => {
        try {
            var n = Path.GetFileName(f); n = n[..^4]; var ext = Path.GetExtension(n); var doc = new XmlDocument(); doc.Load(f);
            byte[] d = ext switch {
                ".ymf" => XmlPso.GetPso(doc).Save(),
                ".ymap" or ".ytyp" => XmlMeta.GetRSCData(doc),
                ".ydr" => XmlMeta.GetYdrData(doc, args[2]), ".ybn" => XmlMeta.GetYbnData(doc), ".ytd" => XmlMeta.GetYtdData(doc, args[2]),
                _ => throw new Exception("Typ? " + ext) };
            if (d == null || d.Length < 32) throw new Exception("leer");
            File.WriteAllBytes(Path.Combine(args[3], n), d); Interlocked.Increment(ref done);
        } catch (Exception e) { Interlocked.Increment(ref err); Console.WriteLine("FEHLER " + Path.GetFileName(f) + ": " + e.Message + "\n" + e.StackTrace?.Split('\n')[0]); }
    });
    Console.WriteLine($"{done} gebaut, {err} Fehler"); return err;
}
if (mode == "dump") {                        // dump <streamdir> <outdir>: liest die fertigen Binaerdateien
    Directory.CreateDirectory(args[2]); int err = 0; var rep = new System.Collections.Concurrent.ConcurrentBag<string>();
    Parallel.ForEach(Directory.GetFiles(args[1]), new ParallelOptions { MaxDegreeOfParallelism = 4 }, f => {
        try {
            var b = File.ReadAllBytes(f); var n = Path.GetFileName(f); var o = Path.Combine(args[2], n);
            uint rv = BitConverter.ToUInt32(b, 0); int ver = BitConverter.ToInt32(b, 4); uint sf = BitConverter.ToUInt32(b, 8), gf = BitConverter.ToUInt32(b, 12);
            if (n.EndsWith(".ymf")) { rep.Add($"{n}|pso|{b.Length}|0|0"); return; }
            if (rv != 0x37435352) throw new Exception("kein RSC7"); long sys = new RpfResourcePageFlags(sf).Size, gfx = new RpfResourcePageFlags(gf).Size;
            string ex = "";
            if (n.EndsWith(".ydr")) {
                var y = new YdrFile(); y.Load(b); var dr = y.Drawable; using var w = new BinaryWriter(File.Create(o + ".bin")); var ms = dr.DrawableModels.High; int gc = ms.Sum(m => m.Geometries.Length); w.Write(gc); long vt = 0;
                foreach (var m in ms) foreach (var g in m.Geometries) {
                    var sh = g.Shader; var tex = sh.ParametersList.Parameters.Where(p => p.DataType == 0).Select(p => (p.Data as TextureBase)?.Name ?? "").FirstOrDefault() ?? "";
                    w.Write(tex); w.Write(sh.FileName.ToString()); w.Write(sh.RenderBucket); var vd = g.VertexData; int vc = vd.VertexCount; w.Write(vc); vt += vc;
                    for (int i = 0; i < vc; i++) { var p = vd.GetVector3(i, 0); var nn = vd.GetVector3(i, 3); var t = vd.GetVector2(i, 6); w.Write(p.X); w.Write(p.Y); w.Write(p.Z); w.Write(nn.X); w.Write(nn.Y); w.Write(nn.Z); w.Write(t.X); w.Write(t.Y); }
                    var ix = g.IndexBuffer.Indices; w.Write(ix.Length); foreach (var i in ix) { if (i >= vc) throw new Exception("Index ausserhalb"); w.Write(i); }
                }
                ex = $"v={vt};lights={dr.LightAttributes?.data_items?.Length ?? 0};bound={(dr.Bound != null ? 1 : 0)}";
            } else if (n.EndsWith(".ybn")) {
                var y = new YbnFile(); y.Load(b); var c = (BoundComposite)y.Bounds; long pc = 0; foreach (var ch in c.Children.data_items) { var g = (BoundGeometry)ch; pc += g.PolygonsCount; if (g is BoundBVH bv && bv.BVH == null) throw new Exception("BVH fehlt"); }
                using var w = new StreamWriter(o + ".txt"); foreach (var ch in c.Children.data_items) { var g = (BoundGeometry)ch; foreach (var p in g.Polygons) if (p is BoundPolygonTriangle t) { var m = p.Material; w.WriteLine(string.Join(" ", new[] { t.Vertex1, t.Vertex2, t.Vertex3 }.Select(v => $"{v.X:F3} {v.Y:F3} {v.Z:F3}")) + $" {m.Type.Index} {m.RoomId}"); } }
                ex = $"polys={pc};box={c.BoxMin}/{c.BoxMax}";
            } else if (n.EndsWith(".ytd")) { var y = new YtdFile(); y.Load(b); ex = "tex=" + y.TextureDict.Textures.data_items.Length; File.WriteAllText(o + ".txt", string.Join("\n", y.TextureDict.Textures.data_items.Select(t => $"{t.Name} {t.Width} {t.Height} {t.Levels} {t.Format}")));
            } else if (n.EndsWith(".ymap")) { var y = new YmapFile(); y.Load(b); var all = y.AllEntities ?? Array.Empty<YmapEntityDef>(); ex = $"ents={all.Length}"; File.WriteAllText(o + ".xml", MetaXml.GetXml(y.Meta)); }
            else if (n.EndsWith(".ytyp")) { var y = new YtypFile(); y.Load(b); ex = $"arch={y.AllArchetypes.Length}"; foreach (var a in y.AllArchetypes) if (a is MloArchetype ml) ex += $";mlo={a.Name}:r{ml.rooms.Length}:p{ml.portals.Length}:e{ml.entities.Length}"; File.WriteAllText(o + ".xml", MetaXml.GetXml(y.Meta)); }
            rep.Add($"{n}|{b.Length}|{sys}|{gfx}|{ex}");
        } catch (Exception e) { Interlocked.Increment(ref err); Console.WriteLine("LESEFEHLER " + Path.GetFileName(f) + ": " + e); }
    });
    File.WriteAllLines(Path.Combine(args[2], "report.txt"), rep.OrderBy(x => x)); Console.WriteLine($"{rep.Count} gelesen, {err} Fehler"); return err;
}
return 1;
