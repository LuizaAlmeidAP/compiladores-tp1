module GenMips (generateMIPS) where

import Control.Monad.State
import AST (Type(..))
import Intermediate


--Geração principal de código MIPS

--Recebe o tuplo (DataEntry, [Instr]) produzido por transProgram e gera o código MIPS completo
generateMIPS :: ([DataEntry], [Instr]) -> String
generateMIPS (entry, instructions) =
    let dataSection = unlines (generateDataSection entry)
        textSection = generateTextSection instructions
    in dataSection ++ "\n" ++ textSection


-- Gera a secção .data com constantes globais auxiliares e as entradas estáticas do programa
generateDataSection :: [DataEntry] -> [String]
generateDataSection entry =
   [ ".data"
    , "  _true_str:  .asciiz \"true\""
    , "  _false_str: .asciiz \"false\""
    , "  _nl:        .asciiz \"\\n\""
    ] ++ concatMap formatDataEntryMIPS entry


-- Gera a secção .text com cabeçalho main, corpo traduzido e syscall de terminação (exit)
generateTextSection :: [Instr] -> String
generateTextSection instructions =
    let header = [".text", ".globl main", "main:"]
        body = concat (evalState (mapM formatInstrMIPS instructions) 0)
        footer = ["  li $v0, 10", "  syscall"]
    in unlines (header ++ body ++ footer)


--Tradução de instruções TAC para MIPS--


formatInstrMIPS :: Instr -> State Int [String]

--Movimentação de valores
formatInstrMIPS (MOVE TypeReal t1 t2) = 
    return ["  mov.s " ++ formatRegister t1 ++ ", " ++ formatRegister t2]
formatInstrMIPS (MOVE _ t1 t2) = 
    return ["  move " ++ formatRegister t1 ++ ", " ++ formatRegister t2]
formatInstrMIPS (MOVEI t1 n) = 
    return ["  li " ++ formatRegister t1 ++ ", " ++ show n]

-- Carregamento de memória e endereços
formatInstrMIPS (LOAD TypeReal t1 var) = 
    return ["  l.s " ++ formatRegister t1 ++ ", " ++ formatVarLabel var]
formatInstrMIPS (LOAD _ t1 var) = 
    return ["  lw " ++ formatRegister t1 ++ ", " ++ formatVarLabel var]
formatInstrMIPS (LOADF t1 label) = 
    return ["  l.s " ++ formatRegister t1 ++ ", " ++ label]
formatInstrMIPS (LOADA t1 label) = 
    return ["  la " ++ formatRegister t1 ++ ", " ++ label]

--Escrita em memória 
formatInstrMIPS (STORE TypeReal t1 var) = 
    return ["  s.s " ++ formatRegister t1 ++ ", " ++ formatVarLabel var]
formatInstrMIPS (STORE _ t1 var) = 
    return ["  sw " ++ formatRegister t1 ++ ", " ++ formatVarLabel var]

--int to real
formatInstrMIPS (INT2REAL fDest tSrc) = 
    let f = formatRegister fDest
        t = formatRegister tSrc
    in return 
    ["  mtc1 " ++ t ++ ", " ++ f,
     "  cvt.s.w " ++ f ++ ", " ++ f]

-- Operações aritméticas
formatInstrMIPS (OP TypeReal op t1 t2 t3) = return (formatOpReal op t1 t2 t3)
formatInstrMIPS (OP _ op t1 t2 t3) = return (formatOpInt op t1 t2 t3)
formatInstrMIPS (OPI op t1 t2 n) = return (formatOpi op t1 t2 n)

--Etiquetas e saltos incondicionais
formatInstrMIPS (LABEL label) = return [label ++ ":"]
formatInstrMIPS(JUMP label) = return ["  j " ++ label]

--Saltos condicionais
formatInstrMIPS (COND TypeReal t1 op t2 trueLabel falseLabel) = return (formatCondReal  t1 op t2 trueLabel falseLabel)
formatInstrMIPS (COND _ t1 op t2 trueLabel falseLabel) = return (formatCondInt t1 op t2 trueLabel falseLabel)
formatInstrMIPS (CONDI t1 op n trueLabel falseLabel) = return (formatCondi t1 op n trueLabel falseLabel)

--Comandos de escrita
formatInstrMIPS (WRITE TypeReal t) = return (formatWriteReal t)
formatInstrMIPS (WRITE TypeInt t) = return (formatWriteInt t)
formatInstrMIPS (WRITE TypeString t) = return (formatWriteString t)
formatInstrMIPS (WRITE TypeBool t) = formatWriteBool t

--Comandos de leitura 
formatInstrMIPS (READ TypeReal var) = return (formatReadReal var)
formatInstrMIPS (READ _ var) = return (formatRead var)
formatInstrMIPS (READSTR var label) = return (formatReadStr var label)


-- Formatação de operações aritméticas e condicionais--

    
--Operações aritmética em vírgula flutuante (coprocessador 1)
formatOpReal :: BinOp -> Temp -> Temp -> Temp -> [String]
formatOpReal op t1 t2 t3 = 
    let f1 = formatRegister t1
        f2 = formatRegister t2
        f3 = formatRegister t3
    in case op of
        OpPlus -> ["  add.s " ++ f1 ++ ", " ++ f2 ++ ", " ++ f3]
        OpMinus -> ["  sub.s " ++ f1 ++ ", " ++ f2 ++ ", " ++ f3]
        OpMult -> ["  mul.s " ++ f1 ++ ", " ++ f2 ++ ", " ++ f3]
        OpRealDiv -> ["  div.s " ++ f1 ++ ", " ++ f2 ++ ", " ++ f3]
        OpDiv -> ["  div.s " ++ f1 ++ ", " ++ f2 ++ ", " ++ f3]
        _   -> error ("Invalid real operator: " ++ show op)

--Operações aritméticas inteiras entre registos
formatOpInt :: BinOp -> Temp -> Temp -> Temp -> [String]
formatOpInt op t1 t2 t3 =
    let r1 = formatRegister t1
        r2 = formatRegister t2
        r3 = formatRegister t3
    in case op of
        OpPlus -> ["  add " ++ r1 ++ ", " ++ r2 ++ ", " ++ r3]
        OpMinus -> ["  sub " ++ r1 ++ ", " ++ r2 ++ ", " ++ r3]
        OpMult -> ["  mul " ++ r1 ++ ", " ++ r2 ++ ", " ++ r3]
        OpDiv -> ["  div " ++ r2 ++ ", " ++ r3, "  mflo " ++ r1]
        OpMod -> ["  div " ++ r2 ++ ", " ++ r3, "  mfhi " ++ r1]
        _   -> error ("Invalid integer operator: " ++ show op)

--Operações aritméticas inteiras com constante imediata
--Usa o registo auxiliar $v1 para evitar qualquer risco de sobrescrever $t0-$t9 usados no TAC
formatOpi :: BinOp -> Temp -> Temp -> Int -> [String]
formatOpi op t1 t2 n =
    let r1 = formatRegister t1
        r2 = formatRegister t2
        num = show n
    in case op of
        OpPlus -> ["  addi " ++ r1 ++ ", " ++ r2 ++ ", " ++ num]
        OpMinus -> ["  addi " ++ r1 ++ ", " ++ r2 ++ ", " ++ show (-n)]
        OpMult -> ["  li $v1, " ++ num,
         "  mul " ++ r1 ++ ", " ++ r2 ++ ", $v1"]
        OpDiv -> ["  li $v1, " ++ num,
            "  div " ++ r2 ++ ", $v1", 
            "  mflo " ++ r1]
        OpMod -> ["  li $v1, " ++ num,
         "  div " ++ r2 ++ ", $v1", "  mfhi " ++ r1]
        _   -> error ("Invalid integer operator: " ++ show op)

--COmparações em vírgula flutuante usando o coprocessador 1 (c.eq.s, c.lt.s, c.le.s)
formatCondReal :: Temp -> BinOp -> Temp -> String -> String -> [String]
formatCondReal t1 op t2 trueLabel falseLabel =
    let f1 = formatRegister t1
        f2 = formatRegister t2
    in case op of
        OpEq -> ["  c.eq.s " ++ f1 ++ ", " ++ f2, "  bc1t " ++ trueLabel, "  j " ++ falseLabel]
        OpNeq -> ["  c.eq.s " ++ f1 ++ ", " ++ f2, "  bc1f " ++ trueLabel, "  j " ++ falseLabel]
        OpLt -> ["  c.lt.s " ++ f1 ++ ", " ++ f2, "  bc1t " ++ trueLabel, "  j " ++ falseLabel]
        OpLteq -> ["  c.le.s " ++ f1 ++ ", " ++ f2, "  bc1t " ++ trueLabel, "  j " ++ falseLabel]
        OpGt -> ["  c.lt.s " ++ f2 ++ ", " ++ f1, "  bc1t " ++ trueLabel, "  j " ++ falseLabel]
        OpGteq -> ["  c.le.s " ++ f2 ++ ", " ++ f1, "  bc1t " ++ trueLabel, "  j " ++ falseLabel] 
        _  -> error ("Invalid real comparison operator: " ++ show op)
            
---Comparações inteiras entre registos
formatCondInt :: Temp -> BinOp -> Temp -> String -> String -> [String]
formatCondInt t1 op t2 trueLabel falseLabel =
    let r1 = formatRegister t1
        r2 = formatRegister t2
        
    in case op of
        OpEq -> ["  beq " ++ r1 ++ ", " ++ r2 ++ ", " ++ trueLabel, "  j " ++ falseLabel]
        OpNeq -> ["  bne " ++ r1 ++ ", " ++ r2 ++ ", " ++ trueLabel, "  j " ++ falseLabel]
        OpLt -> ["  blt " ++ r1 ++ ", " ++ r2 ++ ", " ++ trueLabel, "  j " ++ falseLabel]
        OpLteq -> ["  ble " ++ r1 ++ ", " ++ r2 ++ ", " ++ trueLabel, "  j " ++ falseLabel]
        OpGt -> ["  bgt " ++ r1 ++ ", " ++ r2 ++ ", " ++ trueLabel, "  j " ++ falseLabel]
        OpGteq -> ["  bge " ++ r1 ++ ", " ++ r2 ++ ", " ++ trueLabel, "  j " ++ falseLabel]
        _  -> error ("Invalid integer comparison operator: " ++ show op)

--Comparações inteiras com constante imediata
formatCondi :: Temp -> BinOp -> Int -> String -> String -> [String]
formatCondi t1 op n trueLabel falseLabel =
    let r1 = formatRegister t1
        num = show n
    in case op of
        OpEq -> ["  beq " ++ r1 ++ ", " ++ num ++ ", " ++ trueLabel, "  j " ++ falseLabel]
        OpNeq -> ["  bne " ++ r1 ++ ", " ++ num ++ ", " ++ trueLabel, "  j " ++ falseLabel]
        OpLt -> ["  blt " ++ r1 ++ ", " ++ num ++ ", " ++ trueLabel, "  j " ++ falseLabel]
        OpLteq -> ["  ble " ++ r1 ++ ", " ++ num ++ ", " ++ trueLabel, "  j " ++ falseLabel]
        OpGt -> ["  bgt " ++ r1 ++ ", " ++ num ++ ", " ++ trueLabel, "  j " ++ falseLabel]
        OpGteq -> ["  bge " ++ r1 ++ ", " ++ num ++ ", " ++ trueLabel, "  j " ++ falseLabel]
        _  -> error ("Invalid integer comparison operator: " ++ show op)


--Formatação de Entrada e Saída (syscalls MARS)--


-- Escreve um inteiro (syscall 1) seguido de quebra de linha
formatWriteInt :: Temp -> [String]
formatWriteInt t = 
    [ "  move $a0, " ++ formatRegister t, 
    "  li $v0, 1",
    "  syscall",
    "  li $v0, 4",
    "  la $a0, _nl",
    "  syscall"]

-- Esvreve um número real usando o registo de argumento $f12 (syscall 2) seguido de quebra de linha
formatWriteReal :: Temp -> [String]
formatWriteReal t = 
    [ "  mov.s $f12, " ++ formatRegister t,
    "  li $v0, 2",
    "  syscall",
    "  li $v0, 4",
    "  la $a0, _nl",
    "  syscall"]

--Escreve uma string (syscall 4) seguida de quebra de linha
formatWriteString :: Temp -> [String]
formatWriteString t = 
    [ "  li $v0, 4",
    "  move $a0, " ++ formatRegister t,
    "  syscall",
    "  li $v0, 4",
    "  la $a0, _nl",
    "  syscall"
    ]

--Escreve um valor booleano como "true" ou "false" seguido de quebra de linha
formatWriteBool :: Temp -> State Int [String]
formatWriteBool t = do
    falseLabel <- mipsLabelDuplicate "_write_false_"
    endLabel <- mipsLabelDuplicate "_write_end_"
    let r = formatRegister t
    return 
        [
            "  beq " ++ r ++ ", $zero, " ++ falseLabel,
            "  li $v0, 4",
            "  la $a0, _true_str",
            "  syscall",
            "  j " ++ endLabel,
            falseLabel ++ ":",
            "  li $v0, 4",
            "  la $a0, _false_str",
            "  syscall",
            endLabel ++ ":",
            "  li $v0, 4",
            "  la $a0, _nl",
            "  syscall"
        ]

--Lê um número real da entrada padrão (syscall 6) e guarda-o na variável
formatReadReal :: Var -> [String]
formatReadReal var = 
    [ "  li $v0, 6",
    "  syscall",
    "  s.s $f0, " ++ formatVarLabel var
    ]

--Lê um número inteiro da entrada padrão (syscall 5) e guarda-o na variável
formatRead :: Var -> [String]
formatRead var =
    [ "  li $v0, 5",
    "  syscall",
    "  sw $v0, " ++ formatVarLabel var
    ]

--Lê uma string da entrada padrão (syscall 8) para o buffer reservado e gaurda o endereço na variável
formatReadStr :: Var -> Label -> [String]
formatReadStr var label = 
    [ "  li $v0, 8"
    , "  la $a0, " ++ label
    , "  li $a1, 256" 
    , "  syscall"
    , "  sw $a0, " ++ formatVarLabel var
    ]


--Funções auxiliares de formatação--


--Gera etiquetas unicas para blocos internos de MIPS, evitando colisões
mipsLabelDuplicate :: String -> State Int String
mipsLabelDuplicate prefix = do
    n <- get                  
    put (n + 1)               
    return (prefix ++ show n)

--Formata o nome de um registo temporário (ex: "t0" -> "$t0")
formatRegister :: Temp -> String
formatRegister t = "$" ++ t

-- Prefixa variáveis globais com "_var_" para evitar conflitos com instruções ou etiquetas MIPS
formatVarLabel :: Var -> String
formatVarLabel v = "_var_" ++ v

-- Formata uma entrada de dados estáticos para a secção .data, garantindo alinhamento em .word e .float
formatDataEntryMIPS :: DataEntry -> [String]
formatDataEntryMIPS (DataVar name typeMips value) = 
    ["  .align 2"
    , "  " ++ formatVarLabel name ++ ": " ++ typeMips ++ " " ++ value
    ]

formatDataEntryMIPS (DataString label content) = [
    "  " ++ label ++ ": .asciiz " ++ show content
    ]
formatDataEntryMIPS (DataFloat label value) = [
    "  .align 2",
    "  " ++ label ++ ": .float " ++ show value
    ]
formatDataEntryMIPS (DataBuffer label size) = [
    "  " ++ label ++ ": .space " ++ show size
    ]
