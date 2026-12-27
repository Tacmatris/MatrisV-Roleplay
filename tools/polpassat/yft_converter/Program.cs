using System; using System.IO; using System.Xml; using CodeWalker.GameFiles;
class P { static int Main(string[] a){
  // conv <in.xml> <texfolder> <out>   |  conv dump <in.yft|ytd> <outfolder>
  if(a[0]=="dump"){ var d=File.ReadAllBytes(a[1]); Directory.CreateDirectory(a[2]); string x;
    var e=RpfFile.CreateResourceFileEntry(ref d,0); e.Name=Path.GetFileName(a[1]).ToLower(); e.NameLower=e.Name; d=ResourceBuilder.Decompress(d);
    if(a[1].EndsWith(".yft")){var f=new YftFile(); f.Load(d,e as RpfResourceFileEntry); x=YftXml.GetXml(f,a[2]);}
    else {var f=new YtdFile(); f.Load(d,e as RpfResourceFileEntry); x=YtdXml.GetXml(f,a[2]);}
    File.WriteAllText(Path.Combine(a[2],e.Name+".xml"),x); return 0; }
  var doc=new XmlDocument(); doc.LoadXml(File.ReadAllText(a[0])); byte[] o;
  if(a[0].EndsWith(".yft.xml")) o=XmlYft.GetYft(doc,a[1]).Save(); else o=XmlYtd.GetYtd(doc,a[1]).Save();
  File.WriteAllBytes(a[2],o); Console.WriteLine(a[2]+" "+o.Length); return 0; } }
