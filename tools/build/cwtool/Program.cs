// XML <-> Spieldateien ueber CodeWalker.Core:  toxml <datei> <ordner>  |  tobin <datei.xml> <ordner> [texturordner]
using CodeWalker.GameFiles; using System.Xml;
foreach (var f in Directory.GetFiles(AppContext.BaseDirectory,"strings.txt")) foreach (var l in File.ReadAllLines(f)) JenkIndex.Ensure(l);
if (Environment.GetEnvironmentVariable("CW_NAMES") is string nf) foreach (var l in File.ReadAllLines(nf)) JenkIndex.Ensure(l.Trim());
string mode=args[0], src=args[1], dst=args[2]; Directory.CreateDirectory(dst);
RpfFileEntry Entry(string p, byte[] d){ var e=RpfFile.CreateResourceFileEntry(ref d,0); e.Name=Path.GetFileName(p); e.NameLower=e.Name.ToLower(); return e; }
if (mode=="toxml") {
  var data=File.ReadAllBytes(src); var name=Path.GetFileName(src);
  var e=(RpfResourceFileEntry)Entry(src,data); 
  data=ResourceBuilder.Decompress(data[16..]);
  string x; string ext=Path.GetExtension(src);
  if(ext==".yft"){var y=new YftFile(e); y.Load(data,e); x=YftXml.GetXml(y,dst);} 
  else if(ext==".ydr"){var y=new YdrFile(e); y.Load(data,e); x=YdrXml.GetXml(y,dst);}
  else if(ext==".ytd"){var y=new YtdFile(); y.Load(data,e); x=YtdXml.GetXml(y,dst);}
  else {var y=new YtypFile(); y.Load(data,e); x=MetaXml.GetXml(y,out _);}
  File.WriteAllText(Path.Combine(dst,name+".xml"),x);
} else {
  var doc=new XmlDocument(); doc.Load(src); var name=Path.GetFileNameWithoutExtension(src); var dir=args.Length>3?args[3]:Path.GetDirectoryName(Path.GetFullPath(src));
  byte[] o; string ext=Path.GetExtension(name);
  if(ext==".yft") o=XmlYft.GetYft(doc,dir).Save();
  else if(ext==".ydr") o=XmlYdr.GetYdr(doc,dir).Save();
  else if(ext==".ytd") o=XmlYtd.GetYtd(doc,dir).Save();
  else o=XmlMeta.GetData(doc,MetaFormat.RSC,dir);
  File.WriteAllBytes(Path.Combine(dst,name),o); Console.WriteLine(name+" "+o.Length);
}
