/* Arabicbek Arena — original vocabulary practice and server-scored guest rooms. */
(function(){
"use strict";
const view=document.getElementById('view'), $a=s=>view.querySelector(s);
const bank=Object.fromEntries(Object.entries(BUILTIN).flatMap(([level,lessons])=>lessons.map((x,i)=>[level+':'+i,{title:x.title,words:x.must||x.words||[]}])).filter(([,x])=>x.words.length>=4));
let lesson='A1:0', mode='ar', seconds=120, voice='mp3', timer=null, poll=null, generation=0, busy=false, room='', latest=null;
const invite=new URL(location.href).searchParams.get('arena')||'';
const storageKey=k=>'arena:'+k+':'+(user?.uid||user?.name||'guest');
const get=(k,d)=>store.get(storageKey(k))??d, put=(k,v)=>store.set(storageKey(k),v);
function escape(s){return esc(String(s??''))}
function shuffle(xs){let a=xs.slice();for(let i=a.length-1;i>0;i--){let j=Math.floor(Math.random()*(i+1));[a[i],a[j]]=[a[j],a[i]]}return a}
function clean(){generation++;clearInterval(timer);clearInterval(poll);timer=poll=null;latest=null;busy=false;stopSpeech()}
function shell(html){view.innerHTML='<div id="arena-screen" class="arena">'+html+'</div>';window.scrollTo(0,0)}
function button(id,label,alt=false){return '<button class="btn'+(alt?' alt':'')+'" id="'+id+'" type="button">'+label+'</button>'}
function bind(id,fn){let x=$a('#'+id);if(x)x.onclick=fn}
function back(label='Arena bosh sahifasi'){return '<button class="back" id="arena-back">‹ '+label+'</button>'}
function route(){clean();setTab(5);menu()}
function voices(){loadVoices();return AR_VOICES||[]}
function say(ar){if(voice==='mp3'){speak(ar,false,true);return}const v=voices().find(v=>v.voiceURI===voice);if(!v){toast('Tanlangan qurilma ovozi mavjud emas; MP3 ishlatiladi.');speak(ar,false,true);return}stopSpeech();try{let u=new SpeechSynthesisUtterance(ar);u.voice=v;u.lang=v.lang;u.rate=.85;speechSynthesis.speak(u)}catch(e){speak(ar,false,true)}}
function selectLesson(){return '<label>Daraja va mavzu<select id="arena-lesson">'+Object.entries(bank).map(([k,v])=>'<option value="'+k+'" '+(k===lesson?'selected':'')+'>'+k.split(':')[0]+' · '+(+k.split(':')[1]+1)+' — '+escape(v.title)+'</option>').join('')+'</select></label>'}
function menu(){
 clean();setTab(5);
 const rec=get('record',0), coins=get('coins',0);
 shell('<section class="arena-hero"><span>ARABICBEK</span><h1>🏆 Lug‘at arenasi</h1><p>Bilimingizni mustahkamlang va do‘stlaringiz bilan bellashing.</p><div class="arena-stats"><b>'+rec+' <small>Rekord</small></b><b>'+coins+' <small>Arena tangasi</small></b></div></section>'+
 selectLesson()+
 '<div class="arena-grid">'+button('solo','🎯 Yakka o‘yin',true)+button('online','⚡ Onlayn turnir',true)+button('team','👥 Jamoaviy poyga',true)+button('mistakes','📚 Xatolar daftari',true)+button('rank','🏅 Umumiy reyting',true)+button('history','🕘 Tarix va medallar',true)+'</div>'+
 '<label>Arabcha ovoz<select id="arena-voice"><option value="mp3">Ilovadagi MP3 (standart)</option>'+voices().map(v=>'<option value="'+escape(v.voiceURI)+'">'+escape(v.name)+' — '+escape(v.lang)+'</option>').join('')+'</select></label><p class="m">Erkak/ayol qurilma ovozi o‘rnatilgan bo‘lsa, ro‘yxatdan tanlanadi. MP3 hamma uchun mavjud.</p>');
 $a('#arena-lesson').onchange=e=>lesson=e.target.value;
 $a('#arena-voice').value=voice;$a('#arena-voice').onchange=e=>{voice=e.target.value;put('voice',voice)};
 bind('solo',soloSetup);bind('online',()=>onlineSetup());bind('team',teamSetup);bind('mistakes',mistakes);bind('rank',()=>rank('week'));bind('history',history);
}
// Original short context questions with unambiguous Uzbek hints; keyed to actual vocabulary.
const gaps={
'A1:0':[['هٰذَا ___ جَدِيدٌ.','Bu yangi o‘quvchi.','طَالِبٌ'],['هٰذِهِ ___ كَبِيرَةٌ.','Bu katta maktab.','مَدْرَسَةٌ'],['هٰذِهِ ___ وَاحِدَةٌ.','Bu bitta so‘z.','كَلِمَةٌ']],
'A1:1':[['هٰذَا دَرْسٌ ___.','Bu oson dars.','سَهْلٌ'],['هٰذَا سُؤَالٌ ___.','Bu qiyin savol.','صَعْبٌ'],['هٰذَا مَوْضُوعٌ ___.','Bu muhim mavzu.','مُهِمٌّ']],
'A1:2':[['___ يَا صَدِيقِي!','Xush kelibsiz, do‘stim!','أَهْلًا وَسَهْلًا'],['___، أَيْنَ الْمَدْرَسَةُ؟','Iltimos, maktab qayerda?','مِنْ فَضْلِكَ'],['___ يَا صَدِيقِي!','Ko‘rishguncha, do‘stim!','إِلَى اللِّقَاءِ']],
'A1:3':[['___ طَالِبٌ.','U (erkak) talaba.','هُوَ'],['___ طَالِبَةٌ.','U (ayol) talaba.','هِيَ'],['___ كِتَابٌ.','Bu kitob.','هٰذَا']],
'A1:4':[['هٰذِهِ ___.','Bu stol.','طَاوِلَةٌ'],['هٰذَا ___.','Bu stul.','كُرْسِيٌّ'],['هٰذِهِ ___.','Bu sumka.','حَقِيبَةٌ']],
'A2:0':[['هٰذِهِ ___.','Bu chipta.','تَذْكِرَةٌ'],['هٰذَا ___ كَبِيرٌ.','Bu katta aeroport.','مَطَارٌ'],['هٰذَا ___ جَدِيدٌ.','Bu yangi mehmonxona.','فُنْدُقٌ']],
'B1:0':[['هٰذَا ___ جَدِيدٌ.','Bu yangi loyiha.','مُشْرُوعٌ'],['هٰذِهِ ___ مُهِمَّةٌ.','Bu muhim tajriba.','تَجْرِبَةٌ'],['هٰذِهِ ___ جَيِّدَةٌ.','Bu yaxshi imkoniyat.','فُرْصَةٌ']],
'B2:0':[['___ ظَاهِرَةٌ اِقْتِصَادِيَّةٌ.','Inflyatsiya iqtisodiy hodisadir.','تَضَخُّمٌ'],['___ مُشْكِلَةٌ اِجْتِمَاعِيَّةٌ.','Ishsizlik ijtimoiy muammodir.','بَطَالَةٌ'],['هٰذَا ___ جَدِيدٌ.','Bu yangi investitsiya.','اِسْتِثْمَارٌ']],
'C1:0':[['هٰذِهِ ___ عِلْمِيَّةٌ.','Bu ilmiy gipoteza.','فَرَضِيَّةٌ'],['هٰذَا ___ جَدِيدٌ.','Bu yangi tushuncha.','مَفْهُومٌ'],['هٰذَا ___ عِلْمِيٌّ.','Bu ilmiy atama.','مُصْطَلَحٌ']]
};
function questions(type, words=bank[lesson].words){
 if(type==='gap')return shuffle((gaps[lesson]||[]).map(([prompt,hint,ar])=>({prompt,hint,ar,uz:words.find(w=>w[0]===ar)?.[1]||hint,correct:ar,options:shuffle([ar,...shuffle([...new Set(words.map(w=>w[0]).filter(x=>x!==ar))]).slice(0,3)])})));
 return shuffle(words).slice(0,15).map(w=>{let answer=type==='uz'?w[0]:w[1],idx=type==='uz'?0:1;
 return {prompt:type==='audio'?'Ovozni tinglang':type==='uz'?w[1]:w[0],ar:w[0],uz:w[1],correct:answer,options:shuffle([answer,...shuffle([...new Set(words.map(x=>x[idx]).filter(x=>x!==answer))]).slice(0,3)])}});
}
function soloSetup(){clean();shell(back()+'<h2>Yakka o‘yin</h2><label>Mashq turi<select id="amode"><option value="ar">Arabcha → O‘zbekcha</option><option value="uz">O‘zbekcha → Arabcha</option><option value="audio">Tinglab topish</option><option value="gap">Jumla to‘ldirish</option></select></label><label>Vaqt<select id="asec"><option value="60">1 daqiqa</option><option value="120" selected>2 daqiqa</option><option value="180">3 daqiqa</option></select></label>'+button('start','Boshlash'));bind('arena-back',menu);bind('start',()=>{mode=$a('#amode').value;seconds=+$a('#asec').value;solo(questions(mode),mode,seconds)})}
function recordMissed(rows){let old=get('missed',[]);put('missed',[...new Map([...old,...rows].map(x=>[x.ar,x])).values()].slice(-300))}
function addHistory(item){put('history',[item,...get('history',[])].slice(0,50))}
function solo(qs,type,duration){clean();let i=0,score=0,correct=0,wrong=[],deadline=Date.now()+duration*1000,locked=false,ended=false;
 function finish(){if(ended||!$a('#arena-screen'))return;ended=true;clearInterval(timer);stopSpeech();let skipped=qs.slice(i);recordMissed(wrong.concat(skipped).map(q=>({ar:q.ar,uz:q.uz})));let best=Math.max(get('record',0),score);put('record',best);put('coins',get('coins',0)+correct);addHistory({kind:'Yakka',score,date:Date.now(),medal:correct===qs.length?'🥇':''});
 shell(back()+'<h2>Natija</h2><div class="arena-hero"><h1>'+score+' ball</h1><p>'+correct+' / '+qs.length+' to‘g‘ri · +'+correct+' Arena tangasi</p></div>'+missedHtml(wrong.concat(skipped))+button('retry','Takrorlash'));bind('arena-back',menu);bind('retry',()=>soloSetup());bindAudio()}
 function render(){if(ended)return;if(i>=qs.length||Date.now()>=deadline)return finish();locked=false;let q=qs[i];shell(back()+'<div class="arena-meter"><b>'+(i+1)+' / '+qs.length+'</b><b id="arena-clock"></b><b>'+score+' ball</b></div><div class="arena-question" dir="auto">'+escape(q.prompt)+'</div>'+(q.hint?'<p class="m">'+escape(q.hint)+'</p>':'')+(type==='audio'||type==='ar'?button('listen','🔊 Tinglash',true):'')+'<div class="arena-options">'+q.options.map((x,n)=>'<button data-opt="'+n+'" dir="auto">'+escape(x)+'</button>').join('')+'</div>');
 bind('arena-back',menu);bind('listen',()=>say(q.ar));$a('#arena-clock').textContent=Math.max(0,Math.ceil((deadline-Date.now())/1000))+' s';
 view.querySelectorAll('[data-opt]').forEach(b=>b.onclick=()=>{if(locked||Date.now()>=deadline)return;locked=true;let ok=q.options[+b.dataset.opt]===q.correct;if(ok){correct++;score+=10;if(type!=='audio')say(q.ar)}else{score-=5;wrong.push(q)}i++;b.classList.add(ok?'arena-ok':'arena-bad');sfx(ok);const g=generation;setTimeout(()=>{if(g===generation&&$a('#arena-screen'))render()},400)});
 }
 if(!qs.length){toast('Savollar yetarli emas');return menu()}render();timer=setInterval(()=>{if(!$a('#arena-screen'))return clean();if(Date.now()>=deadline)return finish();let el=$a('#arena-clock');if(el)el.textContent=Math.ceil((deadline-Date.now())/1000)+' s'},200);
}
function missedHtml(rows){return '<h3>Takrorlanadigan so‘zlar ('+rows.length+')</h3>'+rows.map(x=>'<div class="card arena-word"><b dir="rtl" lang="ar">'+escape(x.ar)+'</b><span>'+escape(x.uz)+'</span><button data-audio="'+escape(x.ar)+'" aria-label="Tinglash">🔊</button></div>').join('')}
function bindAudio(){view.querySelectorAll('[data-audio]').forEach(b=>b.onclick=()=>say(b.dataset.audio))}
function mistakes(){clean();let a=get('missed',[]);shell(back()+'<h2>Xatolar daftari</h2>'+(!a.length?'<p>Hali xato so‘zlar yo‘q.</p>':missedHtml(a)+button('review','Xato so‘zlardan mashq')+button('clear','Daftarni tozalash',true)));bind('arena-back',menu);bindAudio();bind('review',()=>{let w=a.map(q=>[q.ar,q.uz]);if(w.length<2)return toast('Kamida ikki so‘z kerak');solo(questions('ar',w),'ar',120)});bind('clear',()=>{if(confirm('Xatolar daftarini tozalaysizmi?')){put('missed',[]);mistakes()}})}
function history(){clean();let h=get('history',[]);shell(back()+'<h2>Musobaqalar tarixi</h2>'+ (h.length?h.map(x=>'<div class="card">'+escape(x.medal||'')+' <b>'+escape(x.kind)+'</b> · '+x.score+' ball <p class="m">'+new Date(x.date).toLocaleString('uz-UZ')+'</p></div>').join(''):'<p>Hali o‘yinlar yo‘q.</p>'));bind('arena-back',menu)}
function teamSetup(){clean();shell(back()+'<h2>Bir qurilmada jamoaviy poyga</h2><label>Ishtirokchilar<select id="team-n"><option>2</option><option>3</option><option>4</option></select></label><label>Vaqt<select id="team-time"><option value="60">1 daqiqa</option><option value="120">2 daqiqa</option><option value="180">3 daqiqa</option></select></label>'+button('start','Boshlash'));bind('arena-back',menu);bind('start',()=>team(+$a('#team-n').value,+$a('#team-time').value))}
function team(n,duration){clean();let players=Array.from({length:n},(_,i)=>({name:(i+1)+'-o‘yinchi',qs:questions('ar'),i:0,score:0})),end=Date.now()+duration*1000;
 function done(){clearInterval(timer);let sorted=players.slice().sort((a,b)=>b.score-a.score);addHistory({kind:'Jamoaviy poyga',score:sorted[0].score,date:Date.now(),medal:'🥇'});shell(back()+'<h2>Jamoaviy natija</h2>'+ranking(sorted)+button('retry','Yana o‘ynash'));bind('arena-back',menu);bind('retry',teamSetup)}
 function panel(p,i){let q=p.qs[p.i];return '<div class="card arena-team"><b>'+p.name+' · '+p.score+' ball</b>'+(q?'<div class="arena-question" lang="ar">'+escape(q.prompt)+'</div>'+q.options.map((x,j)=>'<button data-team="'+i+'" data-choice="'+j+'">'+escape(x)+'</button>').join(''):'<p>Tugadi</p>')+'</div>'}
 function draw(){if(players.every(p=>p.i>=p.qs.length))return done();shell(back()+'<h2>Jamoaviy poyga <span id="arena-clock"></span></h2><div class="arena-grid">'+players.map(panel).join('')+'</div>');bind('arena-back',menu);view.querySelectorAll('[data-team]').forEach(b=>b.onclick=()=>{if(Date.now()>=end)return done();let p=players[+b.dataset.team],q=p.qs[p.i++];p.score+=q.options[+b.dataset.choice]===q.correct?10:-5;draw()});}
 draw();timer=setInterval(()=>{if(!$a('#arena-screen'))return clean();if(Date.now()>=end)return done();let e=$a('#arena-clock');if(e)e.textContent=Math.ceil((end-Date.now())/1000)+' s'},200);
}
function ranking(players){return '<div class="arena-rank">'+players.map((p,i)=>'<div><span>'+(i===0?'🥇':i===1?'🥈':i===2?'🥉':i+1)+'</span><b>'+escape(p.name)+(p.me?' (siz)':'')+'</b><strong>'+p.score+'</strong></div>').join('')+'</div>'}
function token(){let t=sessionStorage.getItem('arabicbek-arena-cap');if(!t){t=crypto.randomUUID();sessionStorage.setItem('arabicbek-arena-cap',t)}return t}
async function rpc(action,args={}){let body={p_action:action,p_token:token(),...args};let res=await fetch(SB_URL+'/rest/v1/rpc/arena_game',{method:'POST',headers:{apikey:SB_KEY,'Content-Type':'application/json'},body:JSON.stringify(body)});let d=await res.json();if(!res.ok)throw Error(d.message||'Server xatosi');return d}
function onlineSetup(code=''){clean();shell(back()+'<h2>Onlayn turnir</h2><p>15 savol · 20 soniya · 2–30 ishtirokchi. Faqat ism yoki taxallus kiriting: u turnir va umumiy reytingda ko‘rinadi.</p><label>Taxallus<input id="aname" maxlength="24" value="'+escape(user?.name||'')+'"></label><label>Sinf yoki guruh (ixtiyoriy)<input id="aclass" maxlength="40" placeholder="Masalan, A1 guruh"></label>'+button('create','Xona ochish')+'<label>Xona kodi<input id="acode" maxlength="10" value="'+escape(code.toUpperCase())+'"></label>'+button('join','Xonaga qo‘shilish',true)+'<p id="arena-error" role="status" class="m"></p>');
 bind('arena-back',menu);async function action(a){if(busy)return;busy=true;let g=generation;try{let name=$a('#aname').value.trim();if(name.length<2)throw Error('Kamida 2 belgili taxallus kiriting');let c=$a('#acode').value.trim().toUpperCase();if(a==='join'&&!/^[A-F0-9]{10}$/.test(c))throw Error('Xona kodini tekshiring');let d=await rpc(a,{p_name:name,p_lesson:lesson,p_class:$a('#aclass').value.trim(),p_code:c});if(g!==generation)return;room=d.code;openRoom(d)}catch(e){if(g===generation)$a('#arena-error').textContent=e.message}finally{if(g===generation)busy=false}}
 bind('create',()=>action('create'));bind('join',()=>action('join'));}
function openRoom(d){clean();room=d.code;let g=generation,renderKey='',finished=false,fetching=false;
 async function req(action='state',args={}){if(g!==generation)return;if(fetching){if(action!=='state')setTimeout(()=>req(action,args),100);return}fetching=true;try{let data=await rpc(action,{p_code:room,...args});if(g!==generation||!$a('#arena-screen'))return;draw(data)}catch(e){if(g===generation&&$a('#arena-status'))$a('#arena-status').textContent=e.message}finally{fetching=false}}
 function draw(data){latest=data;const key=JSON.stringify([data.phase,data.q,data.answer,data.players,data.missed]);if(key===renderKey){let c=$a('#arena-clock');if(c)c.textContent=data.remaining+' s';return}renderKey=key;
 let url=new URL(location.href);url.search='';url.hash='';url.searchParams.set('arena',data.code);
 let html=back()+'<h2>⚡ Onlayn turnir</h2><p class="m">'+escape(data.class||bank[data.lesson]?.title||data.lesson)+' · '+escape(data.code)+'</p>';
 if(data.phase==='lobby'){html+='<div class="card"><h3>Xona kodi: '+escape(data.code)+'</h3>'+button('share','🔗 Havolani nusxalash',true)+'<p>'+data.players.length+' / 30 ishtirokchi</p></div>'+ranking(data.players)+(data.host?button('begin','Turnirni boshlash'):'<p>Mezbon boshlashini kuting…</p>')}
 else if(data.phase==='countdown'){html+='<div class="arena-hero"><h1 id="arena-clock">'+data.remaining+' s</h1><p>Tayyorlaning!</p></div>'}
 else if(data.phase==='playing'){html+='<div class="arena-meter"><b>'+(data.q+1)+' / 15</b><b id="arena-clock">'+data.remaining+' s</b></div><div class="arena-question" lang="ar" dir="rtl">'+escape(data.question.ar)+'</div>'+button('listen','🔊 Tinglash',true)+'<div class="arena-options">'+data.question.options.map((x,i)=>'<button data-answer="'+i+'" '+(data.answer?'disabled':'')+' class="'+(data.answer?.choice===i?'arena-picked':'')+'">'+escape(x)+'</button>').join('')+'</div>'+(data.answer?'<p>Javob qabul qilindi · '+data.answer.points+' ball. Keyingi savolni kuting.</p>':'')+ranking(data.players)}
 else {html+='<h3>Yakuniy natijalar</h3>'+ranking(data.players)+missedHtml(data.missed||[]);if(!finished){finished=true;clearInterval(poll);recordMissed(data.missed||[]);let i=data.players.findIndex(p=>p.me),score=data.players[i]?.score||0;let medal=i===0?'🥇':i===1?'🥈':i===2?'🥉':'';if(!get('completed:'+data.code,false)){put('completed:'+data.code,true);put('coins',get('coins',0)+Math.floor(score/50));addHistory({kind:'Turnir',score,date:Date.now(),medal})}}}
 shell(html+'<p id="arena-status" class="m" role="status"></p>');bind('arena-back',menu);bind('share',async()=>{try{await navigator.clipboard.writeText(url.href);toast('Havola nusxalandi')}catch(e){prompt('Havolani nusxalang',url.href)}});bind('begin',()=>req('start'));bind('listen',()=>say(data.question.ar));bindAudio();view.querySelectorAll('[data-answer]').forEach(b=>b.onclick=()=>req('answer',{p_q:data.q,p_choice:+b.dataset.answer}));
 }
 draw(d);if(!finished)poll=setInterval(()=>{if(!$a('#arena-screen'))return clean();req()},1200)
}
async function rank(period){clean();let g=generation;shell(back()+'<h2>Turnir reytingi</h2><label>Davr<select id="period"><option value="day">24 soat</option><option value="week">7 kun</option><option value="month">30 kun</option></select></label><p class="m">Eng yuqori yakunlangan turnir natijalari.</p><div id="rank-results">Yuklanmoqda…</div>');bind('arena-back',menu);$a('#period').value=period;$a('#period').onchange=e=>rank(e.target.value);try{let rows=await rpc('rank',{p_period:period});if(g===generation&&$a('#rank-results'))$a('#rank-results').innerHTML=rows.length?ranking(rows):'<p>Hali yakunlangan turnirlar yo‘q.</p>'}catch(e){if(g===generation&&$a('#rank-results'))$a('#rank-results').textContent=e.message}}
document.getElementById('t5').onclick=route;
const nav=document.querySelector('nav.tabs');nav.addEventListener('click',e=>{if(e.target.closest('button')?.id!=='t5')clean()},true);
document.getElementById('out').addEventListener('click',clean,true);
voice=get('voice','mp3');
if(/^[a-f0-9]{10}$/i.test(invite)){
 if(user){setTab(5);onlineSetup(invite)}
 else{const form=document.createElement('form');form.className='card';form.innerHTML='<h3>Turnirga mehmon sifatida qo‘shiling</h3><label>Taxallus<input required minlength="2" maxlength="24" id="invite-name"></label><button class="btn" type="submit">Turnirga kirish</button>';document.querySelector('#login .pad').prepend(form);form.onsubmit=e=>{e.preventDefault();let name=form.querySelector('input').value.trim();if(name.length<2)return;enter({name,type:'username'});setTab(5);onlineSetup(invite)}}
}
})();
