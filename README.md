# Compilador Pascal em Haskell

Este projeto consiste num compilador para um subconjunto da linguagem de programação Pascal, desenvolvido em Haskell com recurso às ferramentas Alex (analisador lexical) e Happy (analisador sintático).

O compilador lê código-fonte (`.pas`), constrói a Árvore de Sintaxe Abstrata (AST), efetua a análise semântica através de uma tabela de símbolos, gera e imprime código intermédio de 3 endereços (TAC) e produz o correspondente código Assembly MIPS em `output.asm`, pronto a executar no simulador MARS.

## Estrutura do Projeto

| Ficheiro | Descrição |
| --- | --- |
| `AST.hs` | Definição dos tipos algébricos da Árvore de Sintaxe Abstrata. |
| `Lexer.x` | Analisador lexical (Alex) com reconhecimento case-insensitive. |
| `Parser.y` | Analisador sintático (Happy) com precedência de operadores. |
| `SymbolTable.hs` | Estrutura e operações da tabela de símbolos. |
| `Semantic.hs` | Verificação de declarações, tipos e promoções numéricas. |
| `Intermediate.hs` | Gerador e impressor de código intermédio de 3 endereços (TAC). |
| `GenMips.hs` | Gerador de código Assembly MIPS compatível com o MARS. |
| `VisualPrint.hs` | Impressão visual da AST e da tabela de símbolos no terminal. |
| `Main.hs` | Menu interativo que executa a compilação e grava `output.asm`. |

## Funcionalidades

### 1. Análise Lexical (`Lexer.x`)

- **Palavras reservadas e identificadores:** reconhecimento case-insensitive da sintaxe base de Pascal (`program`, `var`, `begin`, `end`, `if`, `then`, `else`, `while`, `do`, `read`, `write`, `div`, `mod`, `and`, `or`, `not`).
- **Tipos e literais:** suporte a `integer`, `real`, `boolean` (`true`, `false`) e `string`.
- **Operadores e comentários:** reconhecimento de operadores aritméticos, relacionais, lógicos e de atribuição (`:=`), bem como filtragem de espaços e comentários multilinhas (`{ ... }`).

### 2. Análise Sintática (`Parser.y` e `AST.hs`)

- Validação da estrutura gramatical e construção da AST para declarações de variáveis, blocos `begin ... end`, atribuições, comandos de entrada/saída (`read`, `write`), estruturas condicionais (`if-then`, `if-then-else` com resolução do *dangling else*) e ciclos (`while-do`).
- Regras de precedência e associatividade para expressões aritméticas, relacionais e booleanas.

### 3. Análise Semântica (`SymbolTable.hs` e `Semantic.hs`)

- **Tabela de símbolos:** regista todas as variáveis declaradas e os respetivos tipos, rejeitando declarações duplicadas e utilizações de variáveis não declaradas.
- **Verificação de tipos:** garante condições estritamente booleanas em `if` e `while`, compatibilidade de tipos em atribuições e expressões, restrição de `div` e `mod` a inteiros e validação dos tipos permitidos em `read` (`integer`, `real`, `string`) e `write` (todos os tipos).
- **Promoção implícita:** suporta conversão automática de `integer` para `real` em atribuições, expressões aritméticas, divisão real (`/`) e comparações.

### 4. Geração de Código Intermédio — TAC (`Intermediate.hs`)

- **Linearização:** traduz estruturas de controlo (`if`, `while`) em etiquetas e saltos condicionais e incondicionais.
- **Separação de dados e código:** acumula variáveis globais, literais (`real` e `string`) e *buffers* de leitura numa secção de dados separada das instruções TAC.
- **Abstração de registos e conversões:** utiliza temporários virtuais separados para inteiros/booleanos (`t0`, `t1`, ...) e reais (`f0`, `f1`, ...), inserindo instruções explícitas de conversão inteiro-para-real (`INT2REAL`) sempre que necessário.
- **Visualização:** imprime no terminal tanto a secção de dados como a lista completa de instruções de 3 endereços geradas.

### 5. Geração de Código MIPS (`GenMips.hs`)

- **Suporte nativo a tipos:** mapeia inteiros, booleanos e endereços de *strings* para registos de uso geral (`$t`) e valores reais para o coprocessador de vírgula flutuante (`$f`), garantindo o alinhamento em memória (`.align 2`) na secção `.data`.
- **Conversões e comparações reais:** traduz `INT2REAL` com instruções do coprocessador (`mtc1` e `cvt.s.w`) e implementa as seis comparações de vírgula flutuante (`=`, `<>`, `<`, `<=`, `>`, `>=`).
- **Entrada e saída (`READ`/`WRITE`):** mapeia leitura e escrita dos vários tipos para as *syscalls* do MARS, apresentando booleanos como `"true"`/`"false"` e adicionando quebras de linha no fim de cada `write`.

### 6. Otimizações

- **Instruções imediatas:** deteta operações aritméticas inteiras com constantes literais (ex.: `x + 1`, `x * 2`) e gera instruções com operandos imediatos, evitando alocar registos temporários adicionais.
- **Reciclagem de temporários:** liberta temporários virtuais assim que cada subexpressão termina, prevenindo o esgotamento dos registos físicos do MIPS.
- **Avaliação em curto-circuito:** em expressões lógicas (`and`, `or`, `not`), salta diretamente para a etiqueta final assim que o resultado fica determinado, evitando avaliar subcondições desnecessárias.
- **Reutilização de constantes globais:** partilha constantes auxiliares na secção `.data` (como os literais `"true"`, `"false"` e a quebra de linha `\n`) em todo o programa.

## Casos de Teste

O menu interativo dá acesso direto a duas baterias de testes em formato `.pas`:

- **`testes-certos/` (14 ficheiros):** programas válidos que cobrem declarações, aritmética inteira e real, operadores lógicos e relacionais, condicionais, ciclos, I/O, um teste global (`corretoTudo.pas`) e um programa interativo de demonstração (`corretoDemonstracao.pas`).
- **`testes-errados/` (10 ficheiros):** programas com erros sintáticos e semânticos intencionais (erros gramaticais, tipos incompatíveis, condições não booleanas, variáveis não declaradas e declarações duplicadas).

## Pré-requisitos

- GHC (Glasgow Haskell Compiler)
- Alex e Happy
- Java JDK e MARS (para executar o código MIPS gerado)

## Como Compilar e Executar

Na pasta raiz do projeto, execute por ordem:

```bash
alex Lexer.x
happy Parser.y
ghc Main.hs
./Main
```

No menu interativo, escolha a opção 1 (Testes corretos) ou 2 (Testes errados). Para programas válidos, o compilador apresenta a AST, a tabela de símbolos, o TAC e o código MIPS no terminal, gravando o ficheiro `output.asm` na raiz do projeto.
