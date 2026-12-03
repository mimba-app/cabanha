-- 2026-12-03 — Incidente Cabanha Mãe de Deus abrindo vazia.
-- carregar_dados_cabanha() devolvia ~42 MB (laudos e fotos em base64 dentro das linhas:
-- vacinacoes/exames.laudo_url = texto JSON {nome,tipo,tamanho,b64}; animais.foto_url = data URL).
-- Com cache frio passava do statement_timeout (8s) do authenticated → 500 → app vazio.
--
-- Correção: RPC NOVA carregar_dados_cabanha_v2, idêntica à v1 exceto que tira o base64:
--   * laudo_url grande  -> mesmo JSON sem "b64" + "lazy": true  (front busca sob demanda)
--   * foto_url  grande  -> null + "foto_lazy": true              (front busca em segundo plano)
-- A v1 fica INTOCADA de propósito: clientes antigos (app nativo das lojas, abas abertas) regravam
-- laudo_url/foto_url com o que receberam no bootstrap; se a v1 passasse a omitir o base64, editar
-- um animal/vacina num cliente antigo APAGARIA a foto/laudo. O front novo nunca regrava o que
-- não carregou (ver _laudoParaBanco / foto_lazy no index.html).
-- Isolamento: mesma checagem tem_acesso_tenant() da v1, mesmos grants (só authenticated).
-- Não altera tabela nenhuma (nem template public nem cab_*): não precisa de nova-migration-tenant.

create or replace function public._bootstrap_sem_base64(p_row jsonb, p_col text)
returns jsonb
language plpgsql
immutable
set search_path to 'public'
as $$
declare
  v text := p_row->>p_col;
begin
  if v is null or length(v) <= 2000 then
    return p_row;
  end if;
  if p_col = 'foto_url' then
    return p_row || jsonb_build_object('foto_url', null, 'foto_lazy', true);
  end if;
  -- laudo_url: texto com JSON {nome,tipo,tamanho,b64}
  begin
    return p_row || jsonb_build_object('laudo_url', ((v::jsonb - 'b64') || '{"lazy":true}'::jsonb)::text);
  exception when others then
    -- formato inesperado (não-JSON): ainda assim não manda o conteúdo; o front busca sob demanda
    return p_row || jsonb_build_object('laudo_url', '{"lazy":true}');
  end;
end;
$$;
revoke all on function public._bootstrap_sem_base64(jsonb, text) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.carregar_dados_cabanha_v2(p_tenant_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_schema text;
  v_animais jsonb; v_vac jsonb; v_exam jsonb; v_verm jsonb;
  v_med jsonb; v_evt jsonb; v_est jsonb; v_mov jsonb; v_lanc jsonb; v_pend jsonb; v_usr jsonb;
  v_fontes jsonb; v_acasal jsonb; v_tent jsonb; v_gest jsonb; v_prot jsonb; v_protap jsonb; v_negoc jsonb;
  v_estagios jsonb; v_ativ jsonb; v_trat jsonb;
begin
  if not (select public.tem_acesso_tenant(p_tenant_id)) then
    raise exception 'sem acesso a esta cabanha';
  end if;

  select schema_name into v_schema from public.tenants where id = p_tenant_id;
  if v_schema is null then
    raise exception 'cabanha nao encontrada';
  end if;

  execute format('select coalesce(jsonb_agg(public._bootstrap_sem_base64(to_jsonb(t), ''foto_url'')), ''[]''::jsonb) from (select * from %I.animais where ativo=true order by nome) t', v_schema) into v_animais;
  execute format('select coalesce(jsonb_agg(public._bootstrap_sem_base64(to_jsonb(t), ''laudo_url'')), ''[]''::jsonb) from (select * from %I.vacinacoes order by data desc limit 3000) t', v_schema) into v_vac;
  execute format('select coalesce(jsonb_agg(public._bootstrap_sem_base64(to_jsonb(t), ''laudo_url'')), ''[]''::jsonb) from (select * from %I.exames order by data desc limit 3000) t', v_schema) into v_exam;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.vermifugacoes order by data desc limit 3000) t', v_schema) into v_verm;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.medidas order by data desc limit 3000) t', v_schema) into v_med;
  execute format(
    'select coalesce(jsonb_agg(t), ''[]''::jsonb) from (
       select e.*, coalesce((select jsonb_agg(ea) from %I.eventos_animais ea where ea.evento_id = e.id), ''[]''::jsonb) as eventos_animais
       from %I.eventos e order by e.data desc limit 1000
     ) t', v_schema, v_schema) into v_evt;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.estoque_itens where ativo=true order by nome) t', v_schema) into v_est;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.estoque_movimentos order by criado_em desc limit 500) t', v_schema) into v_mov;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.lancamentos order by data desc limit 1000) t', v_schema) into v_lanc;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.pendencias where resolvida=false order by gerada_em desc) t', v_schema) into v_pend;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select id,login,senha_hash,nome,perfil,ativo,criado_em,auth_user_id,especialidade_reproducao from %I.usuarios order by nome) t', v_schema) into v_usr;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.fontes_cobertura order by criado_em desc) t', v_schema) into v_fontes;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.acasalamentos order by criado_em desc) t', v_schema) into v_acasal;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.tentativas order by data desc) t', v_schema) into v_tent;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.gestacoes order by data_confirmacao desc) t', v_schema) into v_gest;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.protocolos_reproducao where ativo=true order by nome) t', v_schema) into v_prot;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.protocolo_aplicado order by criado_em desc) t', v_schema) into v_protap;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.coberturas_negociadas order by criado_em desc) t', v_schema) into v_negoc;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.reproducao_estagios order by criado_em desc) t', v_schema) into v_estagios;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.reproducao_atividades order by data desc) t', v_schema) into v_ativ;
  execute format('select coalesce(jsonb_agg(t), ''[]''::jsonb) from (select * from %I.tratamentos order by data_inicio desc) t', v_schema) into v_trat;

  return jsonb_build_object(
    'animais', v_animais, 'vacinacoes', v_vac, 'exames', v_exam, 'vermifugacoes', v_verm,
    'medidas', v_med, 'eventos', v_evt, 'estoque_itens', v_est,
    'estoque_movimentos', v_mov, 'lancamentos', v_lanc, 'pendencias', v_pend, 'usuarios', v_usr,
    'fontes_cobertura', v_fontes, 'acasalamentos', v_acasal, 'tentativas', v_tent, 'gestacoes', v_gest,
    'protocolos_reproducao', v_prot, 'protocolo_aplicado', v_protap, 'coberturas_negociadas', v_negoc,
    'reproducao_estagios', v_estagios, 'reproducao_atividades', v_ativ, 'tratamentos', v_trat
  );
end;
$function$
;
revoke all on function public.carregar_dados_cabanha_v2(uuid) from public, anon;
grant execute on function public.carregar_dados_cabanha_v2(uuid) to authenticated;
notify pgrst, 'reload schema';
