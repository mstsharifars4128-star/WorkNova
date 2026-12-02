"use client";
import { useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
type Project = { id: string; title: string; description: string; project_url: string; image_url: string; skills: string[]; is_published: boolean };
export default function PortfolioManager({ initial }: { initial: Project[] }) {
  const [projects, setProjects] = useState(initial); const [title,setTitle]=useState(""); const [description,setDescription]=useState("");
  const [projectUrl,setProjectUrl]=useState(""); const [imageUrl,setImageUrl]=useState(""); const [skills,setSkills]=useState("");
  const [busy,setBusy]=useState(false); const [message,setMessage]=useState(""); const router=useRouter();
  async function add(e:React.FormEvent){e.preventDefault();setBusy(true);setMessage("");
    if(title.trim().length<3){setMessage("Project title must be at least 3 characters.");setBusy(false);return;}
    const urlOk=(v:string)=>!v||/^https:\/\//i.test(v); if(!urlOk(projectUrl)||!urlOk(imageUrl)){setMessage("Project and image links must start with https://");setBusy(false);return;}
    const supabase=createClient();const {data:{user}}=await supabase.auth.getUser();
    if(!user){setMessage("Please sign in again.");setBusy(false);return;}
    const {data,error}=await supabase.from("portfolio_projects").insert({freelancer_id:user.id,title:title.trim(),description:description.trim(),project_url:projectUrl.trim(),image_url:imageUrl.trim(),skills:skills.split(",").map(x=>x.trim()).filter(Boolean).slice(0,15)}).select("id,title,description,project_url,image_url,skills,is_published").single();
    setBusy(false);if(error)setMessage(error.message);else if(data){setProjects(p=>[data as Project,...p]);setTitle("");setDescription("");setProjectUrl("");setImageUrl("");setSkills("");setMessage("Project added.");router.refresh();}
  }
  async function remove(id:string){if(!confirm("Delete this portfolio project?"))return;const {error}=await createClient().from("portfolio_projects").delete().eq("id",id);if(error)setMessage(error.message);else{setProjects(p=>p.filter(x=>x.id!==id));router.refresh();}}
  return <div className="portfolio-manager"><form className="card" onSubmit={add}><h3>Add a portfolio project</h3><div className="field"><label>Project title *</label><input required minLength={3} maxLength={100} value={title} onChange={e=>setTitle(e.target.value)} placeholder="e.g. E-commerce website"/></div><div className="field"><label>Description</label><textarea rows={3} maxLength={2000} value={description} onChange={e=>setDescription(e.target.value)} placeholder="What did you build and what was your role?"/></div><div className="grid profile-fields"><div className="field"><label>Project URL</label><input type="url" value={projectUrl} onChange={e=>setProjectUrl(e.target.value)} placeholder="https://..."/></div><div className="field"><label>Cover image URL</label><input type="url" value={imageUrl} onChange={e=>setImageUrl(e.target.value)} placeholder="https://..."/></div></div><div className="field"><label>Skills used</label><input value={skills} onChange={e=>setSkills(e.target.value)} placeholder="Next.js, Figma, SEO"/></div>{message&&<p className="notice">{message}</p>}<button className="btn" disabled={busy}>{busy?"Adding…":"Add project"}</button></form>
    <div className="portfolio-list">{projects.map(p=><article className="card" key={p.id}>{p.image_url&&<img className="portfolio-cover" src={p.image_url} alt="" loading="lazy"/>}<div className="row"><h3>{p.title}</h3><button className="btn secondary small-btn" type="button" onClick={()=>remove(p.id)}>Delete</button></div><p className="muted">{p.description}</p><div>{(p.skills||[]).map(s=><span className="tag" key={s}>{s}</span>)}</div>{p.project_url&&<a className="text-link" href={p.project_url} target="_blank" rel="noreferrer">View project ↗</a>}</article>)}{!projects.length&&<p className="muted">No portfolio projects yet. Add your best work above.</p>}</div>
  </div>;
}
