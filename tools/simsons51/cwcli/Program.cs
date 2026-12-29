using System; using System.IO; using System.Linq; using System.Text; using CodeWalker.GameFiles;
static class P {
 static int Main(string[] a){
  Directory.CreateDirectory("/tmp/cwtmp");
  switch(a[0]){
   case "yft2xml": { var y=new YftFile(); var d=File.ReadAllBytes(a[1]); RpfFile.LoadResourceFile(y,d,162); Directory.CreateDirectory(a[3]); File.WriteAllText(a[2],YftXml.GetXml(y,a[3])); return 0; }
   case "xml2yft": { var doc=new System.Xml.XmlDocument(); doc.Load(a[1]); var y=XmlYft.GetYft(doc,a[3]); var b=y.Save(); File.WriteAllBytes(a[2],b); Console.WriteLine($"{a[2]} {b.Length}"); return 0; }
   case "ytd2xml": { var y=new YtdFile(); RpfFile.LoadResourceFile(y,File.ReadAllBytes(a[1]),13); Directory.CreateDirectory(a[3]); File.WriteAllText(a[2],YtdXml.GetXml(y,a[3])); return 0; }
   case "xml2ytd": { var doc=new System.Xml.XmlDocument(); doc.Load(a[1]); var y=XmlYtd.GetYtd(doc,a[3]); var b=y.Save(); File.WriteAllBytes(a[2],b); Console.WriteLine($"{a[2]} {b.Length}"); return 0; }
  } return 1; } }
