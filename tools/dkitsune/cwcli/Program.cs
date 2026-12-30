using System; using System.IO; using System.Linq; using System.Text; using CodeWalker.GameFiles;
static class P {
 static void Ext(RpfFile f,string o){
  foreach(var e in f.AllEntries){ if(e is RpfFileEntry fe){ var p=Path.Combine(o,fe.Path.Replace('\\','/')); Console.WriteLine($"{fe.Path} {fe.GetFileSize()} {fe.GetType().Name}");
    if(fe.Name.EndsWith(".rpf"))continue; byte[] d=null; try{d=f.ExtractFile(fe);}catch(Exception x){Console.WriteLine("ERR "+x.Message);} if(d==null){Console.WriteLine("NULL");continue;}
    if(fe is RpfResourceFileEntry re) d=ResourceBuilder.AddResourceHeader(re,ResourceBuilder.Compress(d));
    Directory.CreateDirectory(Path.GetDirectoryName(p)); File.WriteAllBytes(p,d);} }
  if(f.Children!=null) foreach(var c in f.Children) Ext(c,o);
 }
 static int Main(string[] a){
  switch(a[0]){
   case "rpf": { var f=new RpfFile(a[1],Path.GetFileName(a[1])); f.ScanStructure(s=>{},s=>Console.WriteLine("E "+s)); Console.WriteLine(f.Encryption); Ext(f,a[2]); return 0; }
   case "yft2xml": { var y=new YftFile(); RpfFile.LoadResourceFile(y,File.ReadAllBytes(a[1]),162); Directory.CreateDirectory(a[3]); File.WriteAllText(a[2],YftXml.GetXml(y,a[3])); return 0; }
   case "xml2yft": { var doc=new System.Xml.XmlDocument(); doc.Load(a[1]); var y=XmlYft.GetYft(doc,a[3]); var b=y.Save(); File.WriteAllBytes(a[2],b); Console.WriteLine($"{a[2]} {b.Length}"); return 0; }
   case "ytd2xml": { var y=new YtdFile(); RpfFile.LoadResourceFile(y,File.ReadAllBytes(a[1]),13); Directory.CreateDirectory(a[3]); File.WriteAllText(a[2],YtdXml.GetXml(y,a[3])); return 0; }
   case "xml2ytd": { var doc=new System.Xml.XmlDocument(); doc.Load(a[1]); var y=XmlYtd.GetYtd(doc,a[3]); var b=y.Save(); File.WriteAllBytes(a[2],b); Console.WriteLine($"{a[2]} {b.Length}"); return 0; }
  } return 1; } }
