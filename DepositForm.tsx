 "use client";
import { useState } from "react";
export default function DepositForm() {
 const [amount,setAmount]=useState("500"); const [phone,setPhone]=useState(""); const [error,setError]=useState(""); const [busy,setBusy]=useState(false);
 async function submit(e:React.FormEvent){e.preventDefault();setBusy(true);setError("");
  try { const res=await fetch("/api/payments/checkout",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({amount:Number(amount),phone})});
   const data=await res.json(); if(!res.ok) throw new Error(data.error||"Could not start payment.");
   window.location.assign(data.checkoutUrl);
  } catch(err){setError(err instanceof Error?err.message:"Payment setup failed.");setBusy(false);}
 }
 return <form onSubmit={submit}><div className="field"><label>Deposit amount (BDT)</label><input type="number" min="10" max="500000" step="1" required value={amount} onChange={e=>setAmount(e.target.value)}/></div><div className="field"><label>Bangladesh mobile number</label><input type="tel" required value={phone} onChange={e=>setPhone(e.target.value)} placeholder="01XXXXXXXXX" pattern="([+]?[8]{2})?01[3-9][0-9]{8}"/></div><p className="muted" style={{fontSize:13}}>Minimum ৳10 · Maximum ৳500,000 per transaction. Provider fees may apply.</p><button className="btn" disabled={busy}>{busy?"Connecting securely…":"Continue to secure checkout"}</button>{error&&<p className="notice error">{error}</p>}</form>;
}