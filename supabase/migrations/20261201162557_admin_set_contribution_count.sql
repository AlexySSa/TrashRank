create or replace function public.admin_set_contribution_count(p_member uuid,p_expected integer,p_count integer)
returns integer language plpgsql security definer set search_path='' as $$
declare h uuid; old_count integer; delta integer; removed integer;
begin
 select house_id into h from public.members where id=auth.uid() and active and role='admin';
 if h is null then raise exception 'Sin permiso' using errcode='42501'; end if;
 if p_member is null or p_expected is null or p_count is null or p_expected<0 or p_count<0 then raise exception 'Cantidad inválida'; end if;
 if not exists(select 1 from public.members where id=p_member and house_id=h and active) then raise exception 'Miembro inválido' using errcode='42501'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_member::text,0));
 select count(*) into old_count from public.contributions where house_id=h and member_id=p_member;
 if old_count<>p_expected then raise exception 'El total cambió. Actualiza la página e inténtalo de nuevo.'; end if;
 delta:=p_count-old_count;
 if abs(delta)>100 then raise exception 'Máximo 100 cambios por operación'; end if;
 if delta>0 then
   insert into public.contributions(house_id,member_id,kind) select h,p_member,'general' from pg_catalog.generate_series(1,delta);
 elsif delta<0 then
   delete from public.contributions c where c.id in (
     select x.id from public.contributions x where x.house_id=h and x.member_id=p_member
     and not exists(select 1 from public.wall_posts w where w.contribution_id=x.id)
     and not exists(select 1 from public.reactions r where r.contribution_id=x.id)
     order by x.created_at desc,x.id desc limit -delta
   );
   get diagnostics removed=row_count;
   if removed<>-delta then raise exception 'No hay suficientes registros sin comentarios o reacciones. Revisa el historial.'; end if;
 end if;
 return p_count;
end;
$$;
revoke all on function public.admin_set_contribution_count(uuid,integer,integer) from public,anon,authenticated;
grant execute on function public.admin_set_contribution_count(uuid,integer,integer) to authenticated;