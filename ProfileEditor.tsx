"use client";
import { useState } from "react";
import { createClient } from "@/lib/supabase/client";

type Profile = {
  id: string; full_name: string; avatar_url: string | null; bio: string | null;
  professional_title: string | null; location: string | null; hourly_rate: number | null;
  skills: string[] | null; experience_years: number | null; languages: string[] | null;
};
type Project = { id: string; title: string; description: string; image_url: string | null; project_url: string | null; skills: string[] | null; created_at: string };
export default function ProfileEditor({ profile, projects: initialProjects }: { profile: Profile; projects: Project[] }) {
  const supabase = createClient();
  const [form, setForm] = useState({
    full_name: profile.full_name || "", professional_title: profile.professional_title || "",
    location: profile.location || "", avatar_url: profile.avatar_url || "", bio: profile.bio || "",
    hourly_rate: profile.hourly_rate?.toString() || "", experience_years: profile.experience_years?.toString() || "",
    skills: (profile.skills || []).join(", "), languages: (profile.languages || []).join(", ")
  });
  const [projects, setProjects] = useState(initialProjects);
  const [busy, setBusy] = useState(false); const [message, setMessage] = useState("");
  const [project, setProject] = useState({ title: "", description: "", image_url: "", project_url: "", skills: "" });
  const [projectBusy, setProjectBusy] = useState(false); const [editingId, setEditingId] = useState<string | null>(null);
  function change(name: string, value: string) { setForm(old => ({ ...old, [name]: value })); }
  async function saveProfile(e: React.FormEvent) {
    e.preventDefault(); setBusy(true); setMessage("");
    const { error } = await supabase.from("profiles").update({
      full_name: form.full_name.trim(), professional_title: form.professional_title.trim(),
      location: form.location.trim() || null, avatar_url: form.avatar_url.trim() || null,
      bio: form.bio.trim() || null, hourly_rate: form.hourly_rate ? Number(form.hourly_rate) : null,
      experience_years: form.experience_years ? Number(form.experience_years) : null,
      skills: form.skills.split(",").map(x=>x.trim()).filter(Boolean),
      languages: form.languages.split(",").map(x=>x.trim()).filter(Boolean)
    }).eq("id", profile.id);
    setMessage(error ? error.message : "Profile saved successfully."); setBusy(false);
  }
  async function addProject(e: React.FormEvent) {
    e.preventDefault(); setProjectBusy(true); setMessage("");
    const { data, error } = await supabase.from("portfolio_projects").insert({
      freelancer_id: profile.id, title: project.title.trim(), description: project.description.trim(),
      image_url: project.image_url.trim() || null, project_url: project.project_url.trim() || null,
      skills: project.skills.split(",").map(x=>x.trim()).filter(Boolean)
    }).select("*").single();
    if (error) setMessage(error.message);
    else { setProjects(old => [data, ...old]); setProject({title:"",description:"",image_url:"",project_url:"",skills:""}); setMessage("Portfolio project added."); }
    setProjectBusy(false);
  }
  function editProject(item: Project) {
    setEditingId(item.id);
    setProject({ title: item.title, description: item.description, image_url: item.image_url || "", project_url: item.project_url || "", skills: (item.skills || []).join(", ") });
  }
  async function updateProject(e: React.FormEvent) {
    e.preventDefault(); if (!editingId) return; setProjectBusy(true); setMessage("");
    const { data, error } = await supabase.from("portfolio_projects").update({
      title: project.title.trim(), description: project.description.trim(),
      image_url: project.image_url.trim() || null, project_url: project.project_url.trim() || null,
      skills: project.skills.split(",").map(x=>x.trim()).filter(Boolean), updated_at: new Date().toISOString()
    }).eq("id", editingId).select("*").single();
    if (error) setMessage(error.message);
    else { setProjects(old=>old.map(p=>p.id===editingId?data:p)); setEditingId(null); setProject({title:"",description:"",image_url:"",project_url:"",skills:""}); setMessage("Portfolio project updated."); }
    setProjectBusy(false);
  }
  async function deleteProject(id: string) {
    const { error } = await supabase.from("portfolio_projects").delete().eq("id", id);
    if (error) setMessage(error.message); else { setProjects(old=>old.filter(p=>p.id!==id)); setMessage("Project deleted."); }
  }
  return <div className="profile-editor">
    <section className="card">
      <div className="eyebrow">Freelancer profile</div><h2>Build your professional profile</h2>
      <p className="muted">A complete profile helps clients understand your experience and skills.</p>
      <form onSubmit={saveProfile}>
        <div className="profile-fields">
          <div className="field"><label>Full name</label><input required value={form.full_name} onChange={e=>change("full_name",e.target.value)}/></div>
          <div className="field"><label>Professional title</label><input required placeholder="e.g. Full-stack developer" value={form.professional_title} onChange={e=>change("professional_title",e.target.value)}/></div>
          <div className="field"><label>Location</label><input placeholder="City, Country" value={form.location} onChange={e=>change("location",e.target.value)}/></div>
          <div className="field"><label>Profile photo URL</label><input type="url" placeholder="https://..." value={form.avatar_url} onChange={e=>change("avatar_url",e.target.value)}/></div>
          <div className="field"><label>Hourly rate (BDT)</label><input type="number" min="0" step="1" value={form.hourly_rate} onChange={e=>change("hourly_rate",e.target.value)}/></div>
          <div className="field"><label>Years of experience</label><input type="number" min="0" max="60" value={form.experience_years} onChange={e=>change("experience_years",e.target.value)}/></div>
          <div className="field full"><label>About you</label><textarea rows={5} maxLength={2000} value={form.bio} onChange={e=>change("bio",e.target.value)} placeholder="Describe your experience, strengths and the work you do."/></div>
          <div className="field full"><label>Skills (comma separated)</label><input placeholder="React, UI Design, SEO" value={form.skills} onChange={e=>change("skills",e.target.value)}/></div>
          <div className="field full"><label>Languages (comma separated)</label><input placeholder="Bangla, English" value={form.languages} onChange={e=>change("languages",e.target.value)}/></div>
        </div>
        <button className="btn" disabled={busy}>{busy ? "Saving..." : "Save profile"}</button>
      </form>
      {message && <p className="notice" role="status">{message}</p>}
    </section>
    <section className="card portfolio-editor">
      <div className="eyebrow">Your work</div><h2>Portfolio projects</h2>
      <p className="muted">Add real examples of your work. Use image URLs hosted on a trusted image service.</p>
      <form onSubmit={editingId ? updateProject : addProject}>
        <div className="field"><label>Project title</label><input required maxLength={120} value={project.title} onChange={e=>setProject({...project,title:e.target.value})}/></div>
        <div className="field"><label>Description</label><textarea required rows={4} maxLength={3000} value={project.description} onChange={e=>setProject({...project,description:e.target.value})}/></div>
        <div className="profile-fields">
          <div className="field"><label>Project image URL</label><input type="url" placeholder="https://..." value={project.image_url} onChange={e=>setProject({...project,image_url:e.target.value})}/></div>
          <div className="field"><label>Live project URL</label><input type="url" placeholder="https://..." value={project.project_url} onChange={e=>setProject({...project,project_url:e.target.value})}/></div>
          <div className="field full"><label>Skills used (comma separated)</label><input value={project.skills} onChange={e=>setProject({...project,skills:e.target.value})}/></div>
        </div>
        <button className="btn" disabled={projectBusy}>{projectBusy ? "Saving..." : editingId ? "Save project changes" : "Add portfolio project"}</button>
        {editingId && <button type="button" className="btn secondary" style={{marginLeft:10}} onClick={()=>{setEditingId(null);setProject({title:"",description:"",image_url:"",project_url:"",skills:""});}}>Cancel edit</button>}
      </form>
      <div className="portfolio-list">{projects.map(item=><article className="portfolio-item" key={item.id}>
        {item.image_url && <img src={item.image_url} alt={item.title} />}
        <div><h3>{item.title}</h3><p className="muted">{item.description}</p>{(item.skills||[]).map(skill=><span className="tag" key={skill}>{skill}</span>)}{item.project_url && <p><a className="text-link" href={item.project_url} target="_blank" rel="noreferrer">View project ↗</a></p>}</div>
        <div style={{display:"flex",gap:8,flexWrap:"wrap"}}><button type="button" className="btn secondary" onClick={()=>editProject(item)}>Edit</button><button type="button" className="btn secondary" onClick={()=>deleteProject(item.id)}>Delete</button></div>
      </article>)}
      {!projects.length && <p className="muted">You have not added any portfolio projects yet.</p>}</div>
    </section>
  </div>;
}
