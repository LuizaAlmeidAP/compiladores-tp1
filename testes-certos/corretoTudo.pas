program testeTudo;
var
  x, y : integer;
  r : real;
  ativo, valido : boolean;
  s : string;
begin
  x := 10;
  y := 3;
  r := 2.5;
  s := 'Inicio';
  ativo := true;
  valido := false;

  r := x;

  x := x + 1;
  x := 2 + x;
  x := x - 1;
  x := x * 2;
  x := 3 * x;
  x := x div 2;
  x := x mod 10;

  x := (x + y) * (x - y);
  y := (x div y) + (x mod y);
  r := x / y;
  r := r + 1;
  r := (r * 10.0) - x;

  ativo := (x > y) and not ((x = 0) or (y <= 1));

  if ativo then
    write(ativo);

  if (r >= 1.5) and (r < x) then
    write(r)
  else
    write(s);

  if (x <> y) or false then
    begin
      if true then
        write(x)
    end;

  x := 3;
  while (x > 0) and ativo do
    begin
      x := x - 1;
      write(x)
    end;

  read(x);
  read(r);
  read(s);
  write(x = y)
end.
