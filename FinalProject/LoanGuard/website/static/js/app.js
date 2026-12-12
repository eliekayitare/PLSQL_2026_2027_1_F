

document.addEventListener("DOMContentLoaded", function () {

    console.log("LoanGuard interface initialized.");

    const chartDataElement = document.getElementById(
        "dashboard-chart-data"
    );

    // Other pages do not have dashboard charts.
    if (!chartDataElement) {
        return;
    }

    // Read chart data supplied by Flask.
    const gradeLabels = JSON.parse(
        chartDataElement.dataset.gradeLabels
    );

    const gradeRates = JSON.parse(
        chartDataElement.dataset.gradeRates
    );

    const statusLabels = JSON.parse(
        chartDataElement.dataset.statusLabels
    );

    const statusValues = JSON.parse(
        chartDataElement.dataset.statusValues
    );

    // CREDIT GRADE RISK CHART
    const gradeCanvas = document.getElementById("gradeChart");

    if (gradeCanvas) {

        new Chart(gradeCanvas, {
            type: "bar",

            data: {
                labels: gradeLabels,

                datasets: [{
                    label: "Bad-loan rate (%)",
                    data: gradeRates,
                    borderRadius: 5,

                    backgroundColor: [
                        "#238b70",
                        "#369b7e",
                        "#d5a33c",
                        "#d58a35",
                        "#cf7040",
                        "#bd5147",
                        "#9f3939"
                    ]
                }]
            },

            options: {
                responsive: true,
                maintainAspectRatio: false,

                plugins: {
                    legend: {
                        display: false
                    }
                },

                scales: {
                    y: {
                        beginAtZero: true,
                        max: 45,

                        ticks: {
                            callback: function (value) {
                                return value + "%";
                            }
                        }
                    }
                }
            }
        });
    }

    // LOAN STATUS DISTRIBUTION CHART
    const statusCanvas = document.getElementById("statusChart");

    if (statusCanvas) {

        new Chart(statusCanvas, {
            type: "doughnut",

            data: {
                labels: statusLabels,

                datasets: [{
                    data: statusValues,

                    backgroundColor: [
                        "#3478b9",
                        "#238b70",
                        "#bd5147",
                        "#d5a33c",
                        "#8d79b8",
                        "#64748b"
                    ],

                    borderWidth: 2,
                    borderColor: "#ffffff"
                }]
            },

            options: {
                responsive: true,
                maintainAspectRatio: false,
                cutout: "68%"
            }
        });
    }

});
