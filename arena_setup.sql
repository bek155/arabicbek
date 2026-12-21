-- Arabicbek Arena: isolated schema; guest capabilities are random UUIDs kept on device.
-- No direct table access. Only allow the narrow, validated RPC.
create schema if not exists arena_private;
revoke all on schema arena_private from public, anon, authenticated;
create table if not exists arena_private.bank(
  lesson text primary key, title text not null, words jsonb not null);
create table if not exists arena_private.rooms(
  code text primary key, host uuid not null, lesson text not null references arena_private.bank,
  class_name text not null default '', created timestamptz not null default now(),
  started timestamptz, questions jsonb not null);
create table if not exists arena_private.players(
  room text not null references arena_private.rooms on delete cascade, token uuid not null,
  name text not null, primary key(room,token));
create table if not exists arena_private.answers(
  room text not null, token uuid not null, q int not null check(q between 0 and 14),
  choice int not null check(choice between 0 and 3), points int not null check(points between 0 and 50),
  correct boolean not null, primary key(room,token,q),
  foreign key(room,token) references arena_private.players(room,token) on delete cascade);
create index if not exists arena_players_token_idx on arena_private.players(token);
create index if not exists arena_rooms_created_idx on arena_private.rooms(created);
create index if not exists arena_answers_score_idx on arena_private.answers(room,q,correct);
revoke all on all tables in schema arena_private from public, anon, authenticated;
alter table arena_private.bank enable row level security;
alter table arena_private.rooms enable row level security;
alter table arena_private.players enable row level security;
alter table arena_private.answers enable row level security;

create or replace function arena_private.handle(p_action text,p_code text,p_token uuid,p_name text,p_lesson text,p_class text,p_q int,p_choice int,p_period text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  r arena_private.rooms%rowtype; b arena_private.bank%rowtype;
  w jsonb; opts jsonb; qs jsonb := '[]'; v_index int; correct_idx int;
  v_time timestamptz; v_phase text; v_score int; v_rank int; v_correct boolean; v_answer jsonb;
  v_players jsonb; v_missed jsonb; v_first timestamptz;
begin
  if p_token is null then raise exception 'Ishtirokchi kaliti kerak'; end if;
  if p_action='rank' then
    if p_period not in ('day','week','month') then raise exception 'Davr noto‘g‘ri'; end if;
    v_first := clock_timestamp() - case p_period when 'day' then interval '1 day' when 'week' then interval '7 days' else interval '30 days' end;
    return coalesce((select jsonb_agg(to_jsonb(z) order by z.score desc,z.name) from (
      select p.name, rr.lesson, sum(a.points)::int as score
      from arena_private.rooms rr join arena_private.players p on p.room=rr.code
      join arena_private.answers a on a.room=p.room and a.token=p.token
      where rr.started>=v_first and rr.started+interval '300 seconds'<=clock_timestamp()
      group by rr.code,p.token,p.name,rr.lesson order by score desc,p.name limit 50
    ) z),'[]'::jsonb);
  end if;
  if p_action='create' then
    if char_length(btrim(coalesce(p_name,''))) not between 2 and 24 or char_length(coalesce(p_class,''))>40 then raise exception 'Ism yoki sinf nomi noto‘g‘ri'; end if;
    perform pg_advisory_xact_lock(hashtextextended(p_token::text,0));
    if (select count(*) from arena_private.rooms where host=p_token and created>clock_timestamp()-interval '1 hour')>=5 then raise exception 'Bir soatda 5 ta xona ochish mumkin'; end if;
    select * into b from arena_private.bank where lesson=p_lesson;
    if not found then raise exception 'Dars topilmadi'; end if;
    for w in select x from jsonb_array_elements(b.words) x order by random() limit 15 loop
      select jsonb_agg(z order by random()) into opts from (
        select w->>1 as z union all
        select d.z from (select x->>1 as z from jsonb_array_elements(b.words) x where x->>1<>w->>1 group by x->>1 order by random() limit 3) d
      ) choices;
      if jsonb_array_length(opts)<>4 then raise exception 'Savollar yetarli emas'; end if;
      select ord::int-1 into correct_idx from jsonb_array_elements_text(opts) with ordinality a(t,ord) where t=w->>1;
      qs:=qs||jsonb_build_array(jsonb_build_object('ar',w->>0,'uz',w->>1,'options',opts,'correct',correct_idx));
    end loop;
    p_code:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,10));
    insert into arena_private.rooms(code,host,lesson,class_name,questions) values(p_code,p_token,p_lesson,btrim(coalesce(p_class,'')),qs);
    insert into arena_private.players values(p_code,p_token,btrim(p_name));
  end if;
  select * into r from arena_private.rooms where code=upper(p_code) for update;
  if not found or r.created<clock_timestamp()-interval '2 hours' then raise exception 'Xona topilmadi yoki muddati tugagan'; end if;
  if p_action='join' and not exists(select 1 from arena_private.players where room=r.code and token=p_token) then
    if r.started is not null then raise exception 'Turnir boshlangan'; end if;
    if char_length(btrim(coalesce(p_name,''))) not between 2 and 24 then raise exception 'Ism 2–24 belgi bo‘lsin'; end if;
    if (select count(*) from arena_private.players where room=r.code)>=30 then raise exception 'Xona to‘lgan (30 kishi)'; end if;
    insert into arena_private.players values(r.code,p_token,btrim(p_name));
  end if;
  if not exists(select 1 from arena_private.players where room=r.code and token=p_token) then raise exception 'Avval xonaga qo‘shiling'; end if;
  if p_action='start' then
    if r.host<>p_token or r.started is not null then raise exception 'Faqat xona egasi boshlaydi'; end if;
    if (select count(*) from arena_private.players where room=r.code)<2 then raise exception 'Kamida ikki ishtirokchi kerak'; end if;
    r.started:=clock_timestamp()+interval '3 seconds';
    update arena_private.rooms set started=r.started where code=r.code;
  end if;
  v_time:=clock_timestamp();
  v_index:=case when r.started is null then -2 else floor(extract(epoch from v_time-r.started)/20)::int end;
  v_phase:=case when r.started is null then 'lobby' when v_index<0 then 'countdown' when v_index>=15 then 'finished' else 'playing' end;
  if p_action='answer' then
    if v_phase<>'playing' or p_q is distinct from v_index or p_choice is null or p_choice not between 0 and 3 then raise exception 'Savol vaqti tugagan'; end if;
    if not exists(select 1 from arena_private.answers where room=r.code and token=p_token and q=p_q) then
      v_correct:=p_choice=(r.questions->p_q->>'correct')::int;
      select count(*)::int into v_rank from arena_private.answers where room=r.code and q=p_q and correct;
      v_score:=case when v_correct then greatest(1,50-v_rank-2*greatest(0,floor(extract(epoch from v_time-r.started)-20*p_q)::int-3)) else 0 end;
      insert into arena_private.answers values(r.code,p_token,p_q,p_choice,v_score,v_correct);
    end if;
  elsif p_action not in ('create','join','start','state') then raise exception 'Noma’lum amal'; end if;
  select coalesce(jsonb_agg(to_jsonb(z) order by z.score desc,z.name),'[]') into v_players from (
    select p.name,p.token=p_token as me,coalesce(sum(a.points),0)::int as score
    from arena_private.players p left join arena_private.answers a on a.room=p.room and a.token=p.token
    where p.room=r.code group by p.name,p.token
  ) z;
  if v_phase='playing' then
    select jsonb_build_object('choice',a.choice,'points',a.points) into v_answer from arena_private.answers a where a.room=r.code and a.token=p_token and a.q=v_index;
  elsif v_phase='finished' then
    select coalesce(jsonb_agg(jsonb_build_object('ar',q.v->>'ar','uz',q.v->>'uz')),'[]') into v_missed
    from jsonb_array_elements(r.questions) with ordinality q(v,n)
    left join arena_private.answers a on a.room=r.code and a.token=p_token and a.q=q.n-1
    where a.correct is distinct from true;
  end if;
  return jsonb_build_object('code',r.code,'lesson',r.lesson,'class',r.class_name,'host',r.host=p_token,'phase',v_phase,
    'q',v_index,'remaining',case when v_phase='playing' then greatest(0,ceil(20*(v_index+1)-extract(epoch from v_time-r.started))) when v_phase='countdown' then ceil(extract(epoch from r.started-v_time)) else 0 end,
    'question',case when v_phase='playing' then (r.questions->v_index)-'correct'-'uz' else null end,
    'answer',v_answer,'players',v_players,'missed',v_missed);
end $$;
revoke all on function arena_private.handle(text,text,uuid,text,text,text,int,int,text) from public,anon,authenticated;
grant usage on schema arena_private to anon,authenticated;
grant execute on function arena_private.handle(text,text,uuid,text,text,text,int,int,text) to anon,authenticated;
create or replace function public.arena_game(p_action text,p_code text default '',p_token uuid default null,p_name text default '',p_lesson text default '',p_class text default '',p_q int default null,p_choice int default null,p_period text default 'week')
returns jsonb language sql security invoker set search_path = '' as $$
  select arena_private.handle(p_action,p_code,p_token,p_name,p_lesson,p_class,p_q,p_choice,p_period)
$$;
revoke all on function public.arena_game(text,text,uuid,text,text,text,int,int,text) from public,anon,authenticated;
grant execute on function public.arena_game(text,text,uuid,text,text,text,int,int,text) to anon,authenticated;

insert into arena_private.bank(lesson,title,words) values
('A1:0','Arab alifbosi (28 ta harf) va yozuv yo‘nalishi','[["نَعَمْ","ha","na‘am"],["لَا","yo‘q","la:"],["يَوْمٌ","kun","yavmun"],["لَيْلٌ","tun","laylun"],["مَدْرَسَةٌ","maktab","madrasatun"],["طَالِبٌ","talaba / o‘quvchi","to:libun"],["مُعَلِّمٌ","o‘qituvchi","mu‘allimun"],["اِسْمٌ","ism","ismun"],["كَلِمَةٌ","so‘z","kalimatun"],["حَرْفٌ","harf","harfun"],["وَرَقَةٌ","qog‘oz varag‘i","waraqatun"],["مِمْحَاةٌ","o‘chirg‘ich","mimha:tun"],["مِسْطَرَةٌ","chizg‘ich","mistaratun"],["سَبُّورَةٌ","doska","sabbu:ratun"],["طَبْشُورَةٌ","bo‘r","tabshu:ratun"],["مَكْتَبٌ","yozuv stoli","maktabun"],["مَكْتَبَةٌ","kutubxona","maktabatun"],["دَرْسٌ","dars","darsun"],["لُغَةٌ","til","lug‘atun"],["صَفْحَةٌ","sahifa","safhatun"]]'::jsonb),
('A1:1','Harakatlar (Fatha, Kasra, Zamma), Sukun va Tashdid','[["فَتْحَةٌ","fatha","fathatun"],["كَسْرَةٌ","kasra","kasratun"],["ضَمَّةٌ","zamma","dammatun"],["سُكُونٌ","sukun","suku:nun"],["شَدَّةٌ","tashdid","shaddatun"],["طَوِيلٌ","uzun","tawi:lun"],["قَصِيرٌ","qisqa","qasi:run"],["سَهْلٌ","oson","sahlun"],["صَعْبٌ","qiyin","sa‘bun"],["مُهِمٌّ","muhim","muhimmun"],["تَنْوِينٌ","tanvin","tanwi:nun"],["مَدٌّ","cho‘zish (mad)","maddun"],["صَوْتٌ","tovush","sawtun"],["قِرَاءَةٌ","o‘qish","qira:atun"],["كِتَابَةٌ","yozish","kita:batun"],["نُطْقٌ","talaffuz","nutqun"],["مِثَالٌ","misol","misa:lun"],["صَحِيحٌ","to‘g‘ri","sahi:hun"],["خَطَأٌ","xato","xata’un"],["وَاضِحٌ","aniq, ravshan","wa:dihun"]]'::jsonb),
('A1:2','Salomlashish va tanishish (التَّحِيَّةُ وَالتَّعَارُفُ)','[["أَهْلًا وَسَهْلًا","Xush kelibsiz","ahlan va sahlan"],["تَشَرَّفْنَا","Tanishganimdan xursandman","tasharrafna:"],["مِنْ فَضْلِكَ","Iltimos / Marhamat","min fadlika"],["مِنْ أَيْنَ أَنْتَ؟","Qayerdansiz?","min ayna anta"],["أَنَا مِنْ…","Men …danman","ana min"],["اِسْمِي…","Mening ismim…","ismi:"],["الْحَمْدُ لِلَّهِ","Alhamdulillah (Allohga hamd)","al-hamdu lilla:h"],["إِلَى اللِّقَاءِ","Ko‘rishguncha","ilal-liqo:"],["آسِفٌ","Kechirasiz / Afsusdaman","a:sifun"],["لَا بَأْسَ","Hechqisi yo‘q","la: ba’sa"],["مَرْحَبًا","salom","marhaban"],["صَبَاحُ النُّورِ","xayrli tongga javob","saba:hun-nu:r"],["مَسَاءُ النُّورِ","xayrli kechga javob","masa:un-nu:r"],["كَيْفَ حَالُكِ؟","ahvolingiz qalay? (ayolga)","kayfa ha:luki"],["أَسْكُنُ فِي","men …da yashayman","askunu fi:"],["مَدِينَةٌ","shahar","madi:natun"],["بَلَدٌ","mamlakat","baladun"],["سَعِيدٌ","xursand (erkak)","sa‘i:dun"],["سَعِيدَةٌ","xursand (ayol)","sa‘i:datun"],["تَفَضَّلْ","marhamat (erkakka)","tafaddal"]]'::jsonb),
('A1:3','Oila va kishilik olmoshlari (الْأُسْرَةُ وَالضَّمَائِرُ)','[["أَنْتَ","sen (erkak)","anta"],["أَنْتِ","sen (ayol)","anti"],["هُوَ","u (erkak)","huva"],["هِيَ","u (ayol)","hiya"],["نَحْنُ","biz","nahnu"],["هٰذَا","bu (erkak jins)","ha:za:"],["هٰذِهِ","bu (ayol jins)","ha:zihi"],["مَنْ؟","kim?","man"],["مَا؟","nima?","ma:"],["طَالِبَةٌ","talaba qiz","to:libatun"],["أَنْتُمْ","sizlar","antum"],["هُمْ","ular (erkaklar yoki aralash)","hum"],["عَمٌّ","amaki","‘ammun"],["عَمَّةٌ","amma","‘ammatun"],["خَالٌ","tog‘a","xa:lun"],["خَالَةٌ","xola","xa:latun"],["زَوْجٌ","er","zawjun"],["زَوْجَةٌ","xotin","zawjatun"],["طِفْلٌ","kichik bola","tiflun"],["وَالِدَانِ","ota-ona","wa:lida:ni"]]'::jsonb),
('A1:4','Sonlar (1–10) va «الْـ» aniq artikli','[["طَاوِلَةٌ","stol","to:vilatun"],["كُرْسِيٌّ","stul","kursiyyun"],["فَصْلٌ","sinf / xona","faslun"],["نَافِذَةٌ","deraza","na:fizatun"],["سَاعَةٌ","soat","sa:‘atun"],["حَقِيبَةٌ","sumka / portfel","haqi:batun"],["عِنْدِي","menda bor","‘indi:"],["فِي","ichida / -da","fi:"],["كُتُبٌ","kitoblar","kutubun"],["صَفْرٌ","nol (0)","sifrun"],["أَحَدَ عَشَرَ","o‘n bir (11)","ahada ‘ashara"],["اِثْنَا عَشَرَ","o‘n ikki (12)","isna: ‘ashara"],["عِشْرُونَ","yigirma (20)","‘ishru:na"],["ثَلَاثُونَ","o‘ttiz (30)","sala:su:na"],["أَرْبَعُونَ","qirq (40)","arba‘u:na"],["خَمْسُونَ","ellik (50)","xamsu:na"],["مِائَةٌ","yuz (100)","mi’atun"],["أَلْفٌ","ming (1000)","alfun"],["عَدَدٌ","son, miqdor","‘adadun"],["رَقْمٌ","raqam","raqm(un)"]]'::jsonb),
('A2:0','Kundalik muloqot va xizmatlar','[["مَوْعِدٌ","uchrashuv vaqti","maw‘idun"],["مَحَطَّةٌ","bekat","mahattatun"],["تَذْكِرَةٌ","chipta","tazkiratun"],["رِحْلَةٌ","sayohat","rihlatun"],["مَطَارٌ","aeroport","mata:run"],["فُنْدُقٌ","mehmonxona","funduqun"],["مَطْعَمٌ","restoran","mat‘amun"],["سُوقٌ","bozor","su:qun"],["سِعْرٌ","narx","si‘run"],["خُبْزٌ","non","xubzun"],["حَلِيبٌ","sut","hali:bun"],["خَضْرَاوَاتٌ","sabzavotlar","xadra:wa:tun"],["فَاكِهَةٌ","meva","fa:kihatun"],["مَلَابِسُ","kiyim-kechak","mala:bisu"],["صَيْدَلِيَّةٌ","dorixona","saydaliyyatun"],["طَبِيبٌ","shifokor","tabi:bun"],["مَرِيضٌ","bemor","mari:dun"],["مُسْتَشْفًى","shifoxona","mustashfan"],["شَارِعٌ","ko‘cha","sha:ri‘un"],["جِسْرٌ","ko‘prik","jisrun"],["عُنْوَانٌ","manzil","‘unwa:nun"],["قَرِيبٌ","yaqin","qari:bun"],["بَعِيدٌ","uzoq","ba‘i:dun"],["اِشْتَرَى","sotib oldi","ishtara:"],["اِنْتَظَرَ","kutdi","intazara"]]'::jsonb),
('B1:0','Ta’lim, ish va jamiyat','[["تَجْرِبَةٌ","tajriba","tajribatun"],["مَهَارَةٌ","ko‘nikma","maha:ratun"],["مَسْؤُولِيَّةٌ","mas’uliyat","mas’u:liyyatun"],["مُقَابَلَةٌ","suhbat, uchrashuv","muqa:balatun"],["وَظِيفَةٌ","ish lavozimi","wazi:fatun"],["مُؤَسَّسَةٌ","muassasa","mu’assasatun"],["مُشْرُوعٌ","loyiha","mashru:‘un"],["نَتِيجَةٌ","natija","nati:jatun"],["قَرَارٌ","qaror","qara:run"],["فُرْصَةٌ","imkoniyat","fursatun"],["هَدَفٌ","maqsad","hadafun"],["خُطَّةٌ","reja","xuttatun"],["تَقْرِيرٌ","hisobot","taqri:run"],["مَعْلُومَاتٌ","ma’lumotlar","ma‘lu:ma:tun"],["مَصْدَرٌ","manba","masdarun"],["مُشْكِلَةٌ","muammo","mushkilatun"],["حَلٌّ","yechim","hallun"],["سَبَبٌ","sabab","sababun"],["تَأْثِيرٌ","ta’sir","ta’si:run"],["مُجْتَمَعٌ","jamiyat","mujtama‘un"],["ثَقَافَةٌ","madaniyat","saqa:fatun"],["عَادَةٌ","odat","‘a:datun"],["تَعَاوُنٌ","hamkorlik","ta‘a:wunun"],["اِحْتِرَامٌ","hurmat","ihtira:mun"],["تَطَوُّرٌ","rivojlanish","tatawwurun"],["نَجَاحٌ","muvaffaqiyat","naja:hun"],["فَشَلٌ","muvaffaqiyatsizlik","fashalun"],["اِقْتَرَحَ","taklif qildi","iqtaraha"],["نَاقَشَ","muhokama qildi","na:qasha"],["حَقَّقَ","amalga oshirdi","haqqaqa"]]'::jsonb),
('B2:0','Iqtisodiyot, axborot va atrof-muhit','[["اِقْتِصَادٌ","iqtisodiyot","iqtisa:dun"],["اِسْتِثْمَارٌ","investitsiya","istisma:run"],["إِنْتَاجٌ","ishlab chiqarish","inta:jun"],["اِسْتِهْلَاكٌ","iste’mol","istihla:kun"],["مُنَافَسَةٌ","raqobat","muna:fasatun"],["مِيزَانِيَّةٌ","byudjet","mi:za:niyyatun"],["تَضَخُّمٌ","inflyatsiya","tadax-xumun"],["بَطَالَةٌ","ishsizlik","bata:latun"],["دَخْلٌ","daromad","daxlun"],["نَفَقَاتٌ","xarajatlar","nafaqa:tun"],["مَوَارِدُ","resurslar","mawa:ridu"],["اِسْتِدَامَةٌ","barqarorlik","istida:matun"],["تَلَوُّثٌ","ifloslanish","talawwusun"],["مُنَاخٌ","iqlim","muna:xun"],["طَاقَةٌ مُتَجَدِّدَةٌ","qayta tiklanuvchi energiya","ta:qatun mutajaddidatun"],["إِعَادَةُ التَّدْوِيرِ","qayta ishlash","i‘a:datu t-tadwi:r"],["تَنَوُّعٌ","xilma-xillik","tanawwu‘un"],["نِظَامٌ بِيئِيٌّ","ekotizim","niza:mun bi:’iyyun"],["وَعْيٌ","xabardorlik, anglash","wa‘yun"],["حَمْلَةٌ","kampaniya","hamlatun"],["وَسَائِلُ الإِعْلَامِ","ommaviy axborot vositalari","wasa:’ilu l-i‘la:m"],["مِصْدَاقِيَّةٌ","ishonchlilik","misda:qiyyatun"],["مَحْتَوًى","mazmun, kontent","muhtawan"],["خُصُوصِيَّةٌ","maxfiylik, shaxsiylik","xusu:siyyatun"],["بَيَانَاتٌ","ma’lumotlar (data)","baya:na:tun"],["خَوَارِزْمِيَّةٌ","algoritm","xawa:rizmiyyatun"],["اِبْتِكَارٌ","innovatsiya","ibtika:run"],["تَحْلِيلٌ","tahlil","tahli:lun"],["مُقَارَنَةٌ","taqqoslash","muqa:ranatun"],["مُؤَشِّرٌ","ko‘rsatkich","mu’ashshirun"],["تَوَازُنٌ","muvozanat","tawa:zunun"],["تَحَدٍّ","qiyinchilik, sinov","tahaddin"],["تَدَابِيرُ","chora-tadbirlar","tada:bi:ru"],["اِسْتِرَاتِيجِيَّةٌ","strategiya","istira:ti:jiyyatun"],["تَبَنَّى","qabul qildi, o‘zlashtirdi","tabanna:"]]'::jsonb),
('C1:0','Akademik, falsafiy va tahliliy lug‘at','[["مَنْهَجِيَّةٌ","metodologiya","manhajiyyatun"],["فَرَضِيَّةٌ","gipoteza","faradiyyatun"],["إِشْكَالِيَّةٌ","muammoli masala","ishka:liyyatun"],["اِسْتِدْلَالٌ","dalillardan xulosa chiqarish","istidla:lun"],["اِسْتِنْبَاطٌ","mantiqiy keltirib chiqarish","istinba:tun"],["اِسْتِقْرَاءٌ","induktiv tahlil","istiqra:’un"],["مُسَلَّمَةٌ","aksioma","musallamatun"],["مَفْهُومٌ","tushuncha","mafhu:mun"],["مُصْطَلَحٌ","atama","mustalahun"],["مُقَارَبَةٌ","yondashuv","muqa:rabatun"],["مَنْظُورٌ","nuqtayi nazar","manzu:run"],["سِيَاقٌ","kontekst","siya:qun"],["بِنْيَةٌ","tuzilma","binyatun"],["ظَاهِرَةٌ","hodisa","za:hiratun"],["مُتَغَيِّرٌ","o‘zgaruvchi","mutag‘ayyirun"],["مِعْيَارٌ","mezon","mi‘ya:run"],["مُعْطَيَاتٌ","boshlang‘ich ma’lumotlar","mu‘taya:tun"],["عَيِّنَةٌ","tanlanma, namuna","‘ayyinatun"],["اِرْتِبَاطٌ","bog‘liqlik","irtiba:tun"],["سَبَبِيَّةٌ","sababiylik","sababiyyatun"],["تَنَاقُضٌ","ziddiyat","tana:qudun"],["مُفَارَقَةٌ","paradoks","mufa:raqatun"],["اِتِّسَاقٌ","izchillik","ittisa:qun"],["مَوْضُوعِيَّةٌ","xolislik","mawdu:‘iyyatun"],["تَحَيُّزٌ","tarafkashlik","tahayyuzun"],["مَشْرُوعِيَّةٌ","qonuniylik, legitimlik","mashru:‘iyyatun"],["حَوْكَمَةٌ","samarali boshqaruv","hawkamatun"],["شَفَافِيَّةٌ","shaffoflik","shafa:fiyyatun"],["مُسَاءَلَةٌ","hisobdorlik","musa:’alatun"],["تَفَاوُتٌ","tafovut","tafa:wutun"],["تَهْمِيشٌ","chetga surish","tahmi:shun"],["تَحَوُّلٌ","tub o‘zgarish","tahawwulun"],["اِسْتِشْرَافٌ","istiqbolni oldindan o‘rganish","istishra:fun"],["مُوَاءَمَةٌ","muvofiqlashtirish","muwa:’amatun"],["اِسْتِيعَابٌ","anglab o‘zlashtirish","isti:‘a:bun"],["تَجْرِيدٌ","abstraksiyalash","tajri:dun"],["تَأْوِيلٌ","talqin","ta’wi:lun"],["تَقْوِيمٌ","baholash va tuzatish","taqwi:mun"],["اِسْتِخْلَاصٌ","xulosa chiqarib olish","istixla:sun"],["تَكْيِيفٌ","moslashtirish, sharoitga muvofiqlash","takyi:fun"]]'::jsonb)
on conflict(lesson) do update set title=excluded.title,words=excluded.words;
