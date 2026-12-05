program demoProf;
var
  nome : string;
  nota, exame, faltas, soma, quociente, resto, cont : integer;
  bonus, media, total : real;
  aprovado, distincao : boolean;
begin
  write("=== DEMO COMPILADOR PASCAL ===");
  write("Nome do aluno:");
  read(nome);
  write("Nota do primeiro teste (0 a 20):");
  read(nota);
  write("Nota do segundo teste (0 a 20):");
  read(exame);
  write("Numero de faltas:");
  read(faltas);

  soma := nota + exame;
  quociente := soma div 2;
  resto := soma mod 2;
  media := soma / 2;
  total := media;

  if total > 20.0 then
    total := 20.0;

  aprovado := (total >= 9.5) and (not (faltas > 4));
  distincao := aprovado and ((total >= 17) or (nota = 20));

  write("--- RELATORIO FINAL ---");
  write("Aluno:");
  write(nome);
  write("Soma das notas:");
  write(soma);
  write("Media inteira (div 2):");
  write(quociente);
  write("Resto (mod 2):");
  write(resto);
  write("Media real (/ 2):");
  write(media);
  write("Aprovado:");
  write(aprovado);
  write("Com distincao:");
  write(distincao);

  if aprovado then
    begin
      if distincao then
        write("Resultado: Excelente desempenho!")
      else
        write("Resultado: Aprovado com sucesso.")
    end
  else
    write("Resultado: Reprovado.");

  write("--- CONTAGEM FINAL ---");
  cont := 3;
  while cont > 0 do
    begin
      write(cont);
      cont := cont - 1
    end;

  write("Fim da demonstracao.")
end.
