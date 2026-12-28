// Written by tools/unreal/tabelas.mjs from ios/Dados. Do not edit: change the list there and run it again.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataTable.h"
#include "Tabelas.generated.h"

/** One mission. DT_Missoes. */
USTRUCT(BlueprintType)
struct FLinhaMissoes : public FTableRowBase
{
	GENERATED_BODY()

	/** Place in the list; 7.5 stands between 7 and 8 */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Ordem = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Titulo;
	/** Shown reference */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Passagem;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Lugar;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Resumo;
	/** Somebody is healed or freed */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bCura = false;
	/** Hour at the start */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Hora;
	/** Weather at the start */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Tempo;
	/** Where he stands at the start */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Inicio = FVector::ZeroVector;
	/** Degrees clockwise from north */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Rumo = 0.f;
	/** Words of the end */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText FimTexto;
	/** Row of Versiculos */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName FimVersiculo;
	/** Part of the verse that is shown; empty is all of it */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText FimTrecho;
	/** How many steps */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Passos = 0;
};

/** A named place of a mission. DT_Lugares. */
USTRUCT(BlueprintType)
struct FLinhaLugares : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Missao;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Lugar;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Local = FVector::ZeroVector;
	/** Z is given. Otherwise ask the ground */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bTemAltura = false;
};

/** One step of a mission, in order. DT_Passos. */
USTRUCT(BlueprintType)
struct FLinhaPassos : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Missao;
	/** 0 is the first */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Ordem = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Id;
	/** What ends it: see the plan */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Tipo;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Objetivo;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Detalhe;
	/** Person of the cast */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Quem;
	/** Place or person to reach */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Ate;
	/** Metres round it */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Raio = 0.f;
	/** Metres a second of whom he goes with */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Passo = 0.f;
	/** Who comes along */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) TArray<FName> Discipulos;
	/** The list above counts, also when it is empty */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bTrocaDiscipulos = false;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Gesto;
	/** Part of the body */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Parte;
	/** Words on the button */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Botao;
	/** How long it is held */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Segundos = 0.f;
	/** What he carries */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Coisa;
	/** Where he takes it */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName De;
	/** Changes the hour */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Hora;
	/** Changes the weather */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Tempo;
	/** Seconds until it fails and begins again */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Limite = 0.f;
	/** Words when it failed */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Falhou;
	/** How the one of Quem stays */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName FicaPostura;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName FicaBracos;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName FicaOlha;
	/** Below 0: not said */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float FicaTremor = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bFicaCajado = false;
};

/** What is said, in order. Moment says when. DT_Falas. */
USTRUCT(BlueprintType)
struct FLinhaFalas : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Missao;
	/** Id of the step; None before the first */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Passo;
	/** abertura, falas, depois, opcao or alvo */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Momento;
	/** Id of the choice, or the person */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName De;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Ordem = 0;
	/** Who speaks; None is the teller */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Voz;
	/** Literal verse, or words of the game */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Texto;
	/** Literal quotation */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bBiblia = false;
	/** The label that must stand beside it */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Rotulo;
	/** Row of Versiculos */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Versiculo;
};

/** Who or what stands in the picture of a step. DT_Elenco. */
USTRUCT(BlueprintType)
struct FLinhaElenco : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Missao;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Passo;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Ordem = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Nome;
	/** As the player reads it */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Rotulo;
	/** Rows of Pessoas, one of them */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) TArray<FName> Figura;
	/** Colour of the clothes; -1 not said */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Cor = 0;
	/** Place */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Em;
	/** Comes from there */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName De;
	/** Looks at: ele is Jesus */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Olha;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bTemRumo = false;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Rumo = 0.f;
	/** name, or name:height in metres */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FString Postura;
	/** Metres; 0 not said */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Altura = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Bracos;
	/** A group of so many round that place */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Grupo;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Quantos = 0;
	/** Seed of the group */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Elenco = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Raio = 0.f;
	/** Degrees of the circle that stay open */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Aberto = 0.f;
	/** Metres a second */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Andar = 0.f;
	/** How a group stands */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Ordenado;
	/** Leaves the picture */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bSai = false;
	/** Below 0: not said */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Tremor = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Lampada;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bCajado = false;
	/** A litter */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Maca;
	/** Who lies on it */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Doente;
};

/** A choice within a step. DT_Opcoes. */
USTRUCT(BlueprintType)
struct FLinhaOpcoes : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Missao;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Passo;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Ordem = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Id;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Botao;
	/** False: he stays at the choice */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bSegue = false;
};

/** One of several people whom a step wants him to go to. DT_Alvos. */
USTRUCT(BlueprintType)
struct FLinhaAlvos : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Missao;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Passo;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Ordem = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Quem;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Botao;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Gesto;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Parte;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Segundos = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName FicaEm;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bFicaSai = false;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float FicaPasso = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName FicaPostura;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName FicaBracos;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName FicaOlha;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bFicaCajado = false;
	/** Below 0: not said */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float FicaTremor = 0.f;
};

/** Who stays in the world after a mission. DT_Permanece. */
USTRUCT(BlueprintType)
struct FLinhaPermanece : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Missao;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Ordem = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Nome;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Rotulo;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) TArray<FName> Figura;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Cor = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Em;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bTemRumo = false;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Rumo = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Olha;
	/** Words of the game */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Fala;
	/** Only at night */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bNoite = false;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Altura = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bCajado = false;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Bracos;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FString Postura;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Lampada;
};

/** Literal text of the Bíblia Livre. DT_Versiculos. */
USTRUCT(BlueprintType)
struct FLinhaVersiculos : public FTableRowBase
{
	GENERATED_BODY()

	/** Reference of its passage */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Passagem;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Livro;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Capitulo = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Versiculo = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Rotulo;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Texto;
};

/** Words over the opening film. DT_Abertura. */
USTRUCT(BlueprintType)
struct FLinhaAbertura : public FTableRowBase
{
	GENERATED_BODY()

	/** Seconds */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float De = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Ate = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Texto;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Referencia;
};

/** A body of the street. DT_Pessoas. */
USTRUCT(BlueprintType)
struct FLinhaPessoas : public FTableRowBase
{
	GENERATED_BODY()

	/** Metres */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Altura = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bHomem = false;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Ossos = 0;
};

/** A town. DT_Vilas. */
USTRUCT(BlueprintType)
struct FLinhaVilas : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Titulo;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Local = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Praca = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Casas = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Ruas = 0;
};

/** A landmark of the region. DT_Marcos. */
USTRUCT(BlueprintType)
struct FLinhaMarcos : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Titulo;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Local = FVector::ZeroVector;
};

/** A road between places. DT_Trilhas. */
USTRUCT(BlueprintType)
struct FLinhaTrilhas : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName De;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Para;
	/** Metres */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Largura = 0.f;
	/** Z is 0: lay it on the ground */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) TArray<FVector> Pontos;
};

/** A box that stops somebody or something. DT_Obstaculos. */
USTRUCT(BlueprintType)
struct FLinhaObstaculos : public FTableRowBase
{
	GENERATED_BODY()

	/** Window in which it was found */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Vila;
	/** Its middle */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Local = FVector::ZeroVector;
	/** Half of its size */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Meio = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Yaw = 0.f;
	/** Stops the people who walk */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bPes = false;
	/** Stops the body of the hero */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bCorpo = false;
	/** Cloth of an awning: only the camera meets it */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bPano = false;
	/** The pole of an awning, a stake */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bPoste = false;
	/** The game has no top or no bottom for it: 1 m under the ground and 6 m over it were put here */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bSemLimite = false;
};

/** The leaves of a tree. The camera stops before them, and nothing else does. DT_Copas. */
USTRUCT(BlueprintType)
struct FLinhaCopas : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Vila;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Local = FVector::ZeroVector;
	/** Metres */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Raio = 0.f;
};

/** The leaf of a front door. DT_Portas. */
USTRUCT(BlueprintType)
struct FLinhaPortas : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Casa = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Nome;
	/** The house of Jesus */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bDele = false;
	/** Middle of the closed leaf */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Fechada = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float YawFechada = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Aberta = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float YawAberta = 0.f;
	/** Half of its size */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Meio = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bComecaAberta = false;
};

/** A loose thing that can be pushed, lifted or dropped. DT_Objetos. */
USTRUCT(BlueprintType)
struct FLinhaObjetos : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Id;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Tipo;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Nome;
	/** Its middle */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Local = FVector::ZeroVector;
	/** Half of its size */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Meio = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Yaw = 0.f;
	/** Kilogrammes */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Massa = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Atrito = 0.f;
	/** Restitution */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Quique = 0.f;
	/** Kilogrammes in a cubic metre */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Densidade = 0.f;
	/** Share of a push that it takes */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Empurrao = 0.f;
	/** Stands until something heavy hits it */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bPreso = false;
	/** He can carry it */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bCarrega = false;
	/** A box; the others are round */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bCaixa = false;
};

/** One mesh of a loose thing. The bridge writes the mesh as a shape and leaves out its place. DT_PecasSoltas. */
USTRUCT(BlueprintType)
struct FLinhaPecasSoltas : public FTableRowBase
{
	GENERATED_BODY()

	/** Number of the chunk: "pecas" of vila.json gives the shape for it */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Trecho = 0;
	/** Its name, where it has one */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FString Forma;
	/** Row of Objetos; None belongs to none */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Objeto;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Local = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FQuat Giro = FQuat::Identity;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Escala = FVector::ZeroVector;
	/** Drawn from this distance, in metres */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float De = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Ate = 0.f;
};

/** A cloth of the market that the wind moves. DT_Toldos. */
USTRUCT(BlueprintType)
struct FLinhaToldos : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FString Forma;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Local = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FQuat Giro = FQuat::Identity;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Escala = FVector::ZeroVector;
	/** Moves up to this distance, in metres */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Ate = 0.f;
};

/** A stall, a well or a bench. DT_Bancas. */
USTRUCT(BlueprintType)
struct FLinhaBancas : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Id = 0;
	/** bakery, grains, potter, fruit, fish, well, seat */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Servico;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Local = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Yaw = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bTemVendedor = false;
	/** Z is that of the stall */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Vendedor = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Fregues = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bToldo = false;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Bairro;
};

/** Somebody of the streets, as he is when the street begins. DT_Moradores. */
USTRUCT(BlueprintType)
struct FLinhaMoradores : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Id = 0;
	/** What the player reads */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Rotulo;
	/** Row of Pessoas, or one of the ten older figures */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Figura;
	/** In the colours of the figure */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bSemTingir = false;
	/** Dye 0..7 */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Cor = 0;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bIdoso = false;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bMulher = false;
	/** Metres */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Altura = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Corpulencia = 0.f;
	/** How he walks */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Maneira;
	/** Why he is in the street */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Motivo;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Oficio = 0;
	/** Metres a second */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Passo = 0.f;
	/** The fastest he can go */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float MaisDepressa = 0.f;
	/** Id of his stall; -1 none */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Banca = 0;
	/** Id; -1 nobody */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 ConversaCom = 0;
	/** Id; -1 nobody */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 ViajaCom = 0;
	/** Keeps to the boards of a pier */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bPier = false;
	/** The way is a closed loop; otherwise there and back */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bVolta = false;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Ferramenta;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Carga;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector Local = FVector::ZeroVector;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Rumo = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) bool bOlha = false;
	/** Z is his own */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FVector OlhaPara = FVector::ZeroVector;
	/** Z is 0: lay it on the ground */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) TArray<FVector> Rota;
	/** Hours at which he is out: from, to, from, to */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) TArray<float> NaRua;
};

/** A free gesture of the hero, as the game played it. DT_Gestos. */
USTRUCT(BlueprintType)
struct FLinhaGestos : public FTableRowBase
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly) FText Botao;
	/** File of the bones, 30 pictures a second */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) FString Clipe;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Quadros = 0;
	/** Seconds: the arms set out */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Comeca = 0.f;
	/** The arms are there */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Pleno = 0.f;
	/** They go back */
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Solta = 0.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly) float Fim = 0.f;
};
